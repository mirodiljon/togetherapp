-- ==============================================================================
-- TOGETHER: PRESENCE + LAST SEEN SCHEMA
-- Description:
-- Adds a safe, privacy-first online/offline presence model for the pair.
-- Uses a single row per user with RLS and server-driven last_seen updates.
-- ==============================================================================

CREATE TABLE IF NOT EXISTS public.user_presence (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    pair_id UUID REFERENCES public.couples(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'offline'
        CHECK (status IN ('online', 'connecting', 'offline')),
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    connected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    session_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_presence_pair_id
    ON public.user_presence (pair_id, status, last_seen_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_presence_last_seen
    ON public.user_presence (last_seen_at DESC);

ALTER TABLE public.user_presence ENABLE ROW LEVEL SECURITY;

-- RLS helper: only the logged-in user can manage their own presence row.
CREATE OR REPLACE FUNCTION public.upsert_my_presence(
    p_status TEXT,
    p_session_id TEXT DEFAULT NULL
)
RETURNS public.user_presence
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_pair_id UUID;
    v_row public.user_presence;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.';
    END IF;

    SELECT couple_id INTO v_pair_id
    FROM public.couple_members
    WHERE user_id = v_user_id
    LIMIT 1;

    INSERT INTO public.user_presence (
        user_id,
        pair_id,
        status,
        session_id,
        last_seen_at,
        connected_at,
        updated_at
    )
    VALUES (
        v_user_id,
        v_pair_id,
        p_status,
        p_session_id,
        NOW(),
        NOW(),
        NOW()
    )
    ON CONFLICT (user_id)
    DO UPDATE SET
        pair_id = EXCLUDED.pair_id,
        status = EXCLUDED.status,
        session_id = EXCLUDED.session_id,
        last_seen_at = NOW(),
        updated_at = NOW()
    RETURNING * INTO v_row;

    RETURN v_row;
END;
$$;

DROP POLICY IF EXISTS "presence_select_own_and_partner" ON public.user_presence;
CREATE POLICY "presence_select_own_and_partner"
ON public.user_presence FOR SELECT
TO authenticated
USING (
    user_id = auth.uid()
    OR pair_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "presence_insert_own" ON public.user_presence;
CREATE POLICY "presence_insert_own"
ON public.user_presence FOR INSERT
TO authenticated
WITH CHECK (
    user_id = auth.uid()
);

DROP POLICY IF EXISTS "presence_update_own" ON public.user_presence;
CREATE POLICY "presence_update_own"
ON public.user_presence FOR UPDATE
TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "presence_delete_own" ON public.user_presence;
CREATE POLICY "presence_delete_own"
ON public.user_presence FOR DELETE
TO authenticated
USING (user_id = auth.uid());

-- Optional cleanup helper: marks user offline if they lose connectivity or exit session.
CREATE OR REPLACE FUNCTION public.mark_user_offline()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE public.user_presence
    SET status = 'offline',
        last_seen_at = NOW(),
        updated_at = NOW()
    WHERE user_id = auth.uid();
END;
$$;

-- This function lets the app compute a friendly presence state for a partner.
CREATE OR REPLACE FUNCTION public.partner_presence_summary(p_partner_id UUID)
RETURNS TABLE (
    status TEXT,
    last_seen_at TIMESTAMPTZ,
    is_online BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT
        up.status,
        up.last_seen_at,
        up.status = 'online' AND up.last_seen_at >= NOW() - INTERVAL '45 seconds' AS is_online
    FROM public.user_presence up
    WHERE up.user_id = p_partner_id
    LIMIT 1;
$$;
