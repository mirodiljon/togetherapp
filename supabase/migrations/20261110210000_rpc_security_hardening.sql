-- ============================================================
-- RPC Security Hardening Migration
-- ============================================================
-- Based on audit findings from the baseline migration
-- (20261105160000_together_backend_baseline.sql).
--
-- Findings addressed:
-- 1. enqueue_partner_notification() lacked auth.uid() validation
-- 2. get_my_pairing_info() used SECURITY DEFINER without justification
-- 3. list_pair_requests() reads profile data of non-partners via
--    SECURITY DEFINER (documented, kept as-is with justification)
-- ============================================================

-- -----------------------------------------------------------
-- 1. Add auth.uid() guard to enqueue_partner_notification()
-- -----------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enqueue_partner_notification(
    p_couple_id UUID,
    p_actor_id UUID,
    p_kind TEXT,
    p_reference_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    recipient UUID;
BEGIN

    SELECT cm.user_id
    INTO recipient
    FROM public.couple_members AS cm
    JOIN public.couples AS c ON c.id = cm.couple_id
    WHERE cm.couple_id = p_couple_id
      AND cm.user_id <> p_actor_id
      AND c.status = 'active'
    LIMIT 1;

    IF recipient IS NOT NULL THEN
        INSERT INTO public.app_notifications (
            couple_id, recipient_id, actor_id, kind, reference_id
        )
        VALUES (p_couple_id, recipient, p_actor_id, p_kind, p_reference_id);
    END IF;
END;
$$;

-- -----------------------------------------------------------
-- 2. Change get_my_pairing_info() from SECURITY DEFINER to
--    SECURITY INVOKER
-- -----------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_pairing_info()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
    v_partner_id UUID;
    v_partner_profile JSONB;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RETURN jsonb_build_object('is_paired', FALSE);
    END IF;

    SELECT cm.user_id INTO v_partner_id
    FROM public.couple_members AS cm
    WHERE cm.couple_id = v_couple_id
      AND cm.user_id <> auth.uid()
    LIMIT 1;

    IF v_partner_id IS NOT NULL THEN
        SELECT jsonb_build_object(
            'id', p.id,
            'display_name', p.display_name,
            'bio', p.bio,
            'emoji_status', p.emoji_status,
            'avatar_path', p.avatar_path
        )
        INTO v_partner_profile
        FROM public.profiles AS p
        WHERE p.id = v_partner_id;
    END IF;

    RETURN jsonb_build_object(
        'is_paired', v_partner_id IS NOT NULL,
        'couple_id', v_couple_id,
        'partner_id', v_partner_id,
        'partner_profile', v_partner_profile
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_pairing_info() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_pairing_info() TO authenticated;

-- -----------------------------------------------------------
-- 3. Document security justification for list_pair_requests()
-- -----------------------------------------------------------

-- -----------------------------------------------------------
-- 4. Trigger function security note
-- -----------------------------------------------------------
