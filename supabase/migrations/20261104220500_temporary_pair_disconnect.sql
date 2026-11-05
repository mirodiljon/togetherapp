CREATE TABLE IF NOT EXISTS public.couple_disconnect_approvals (
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    requested_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (couple_id, user_id)
);

ALTER TABLE public.couple_disconnect_approvals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.couple_disconnect_approvals
    FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_pair_disconnect_status()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active pair is required.'
            USING ERRCODE = '42501';
    END IF;

    RETURN jsonb_build_object(
        'requested_by_me',
        EXISTS (
            SELECT 1
            FROM public.couple_disconnect_approvals
            WHERE couple_id = v_couple_id
              AND user_id = v_user_id
              AND requested_at >= NOW() - INTERVAL '30 days'
        ),
        'requested_by_partner',
        EXISTS (
            SELECT 1
            FROM public.couple_disconnect_approvals
            WHERE couple_id = v_couple_id
              AND user_id <> v_user_id
              AND requested_at >= NOW() - INTERVAL '30 days'
        )
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.request_pair_disconnect()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
    v_partner_approved BOOLEAN;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active pair is required.'
            USING ERRCODE = '42501';
    END IF;

    PERFORM 1
    FROM public.couples
    WHERE id = v_couple_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'The active pair no longer exists.'
            USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.couple_members
        WHERE couple_id = v_couple_id
          AND user_id = v_user_id
    ) THEN
        RAISE EXCEPTION 'You are not a member of this pair.'
            USING ERRCODE = '42501';
    END IF;

    DELETE FROM public.couple_disconnect_approvals
    WHERE couple_id = v_couple_id
      AND requested_at < NOW() - INTERVAL '30 days';

    SELECT EXISTS (
        SELECT 1
        FROM public.couple_disconnect_approvals
        WHERE couple_id = v_couple_id
          AND user_id <> v_user_id
          AND requested_at >= NOW() - INTERVAL '30 days'
    )
    INTO v_partner_approved;

    IF v_partner_approved THEN
        DELETE FROM public.shared_locations
        WHERE couple_id = v_couple_id;

        DELETE FROM public.couple_members
        WHERE couple_id = v_couple_id;

        DELETE FROM public.couple_disconnect_approvals
        WHERE couple_id = v_couple_id;

        RETURN TRUE;
    END IF;

    INSERT INTO public.couple_disconnect_approvals (couple_id, user_id)
    VALUES (v_couple_id, v_user_id)
    ON CONFLICT (couple_id, user_id)
    DO UPDATE SET requested_at = NOW();

    RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_pair_disconnect_request()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active pair is required.'
            USING ERRCODE = '42501';
    END IF;

    DELETE FROM public.couple_disconnect_approvals
    WHERE couple_id = v_couple_id
      AND user_id = v_user_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.decline_pair_disconnect_request()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active pair is required.'
            USING ERRCODE = '42501';
    END IF;

    DELETE FROM public.couple_disconnect_approvals
    WHERE couple_id = v_couple_id
      AND user_id <> v_user_id
      AND requested_at >= NOW() - INTERVAL '30 days';
END;
$$;

REVOKE ALL ON FUNCTION public.get_pair_disconnect_status()
    FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_pair_disconnect()
    FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_pair_disconnect_request()
    FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.decline_pair_disconnect_request()
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_pair_disconnect_status()
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_pair_disconnect()
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_pair_disconnect_request()
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.decline_pair_disconnect_request()
    TO authenticated;
