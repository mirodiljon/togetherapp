CREATE TABLE IF NOT EXISTS public.shared_locations (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT shared_locations_coordinates_pair CHECK (
        (latitude IS NULL AND longitude IS NULL)
        OR (
            latitude IS NOT NULL
            AND longitude IS NOT NULL
            AND latitude BETWEEN -90 AND 90
            AND longitude BETWEEN -180 AND 180
        )
    )
);

CREATE INDEX IF NOT EXISTS shared_locations_couple_id_idx
    ON public.shared_locations (couple_id);

ALTER TABLE public.shared_locations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS shared_locations_select_couple_members
    ON public.shared_locations;
CREATE POLICY shared_locations_select_couple_members
    ON public.shared_locations
    FOR SELECT
    TO authenticated
    USING (couple_id = public.get_my_couple_id());

REVOKE ALL ON TABLE public.shared_locations FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.shared_locations TO authenticated;

CREATE OR REPLACE FUNCTION public.start_my_location_sharing()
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

    INSERT INTO public.shared_locations (
        user_id,
        couple_id,
        latitude,
        longitude,
        updated_at
    )
    VALUES (v_user_id, v_couple_id, NULL, NULL, NOW())
    ON CONFLICT (user_id)
    DO UPDATE SET
        couple_id = EXCLUDED.couple_id,
        latitude = NULL,
        longitude = NULL,
        updated_at = NOW();
END;
$$;

CREATE OR REPLACE FUNCTION public.update_my_location(
    p_latitude DOUBLE PRECISION,
    p_longitude DOUBLE PRECISION
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.'
            USING ERRCODE = '42501';
    END IF;

    IF p_latitude IS NULL OR p_latitude NOT BETWEEN -90 AND 90
       OR p_longitude IS NULL OR p_longitude NOT BETWEEN -180 AND 180 THEN
        RAISE EXCEPTION 'Coordinates are outside the valid range.'
            USING ERRCODE = '22023';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active pair is required.'
            USING ERRCODE = '42501';
    END IF;

    UPDATE public.shared_locations
    SET latitude = p_latitude,
        longitude = p_longitude,
        updated_at = NOW()
    WHERE user_id = auth.uid()
      AND couple_id = v_couple_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Location sharing has not been enabled.'
            USING ERRCODE = '42501';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.stop_my_location_sharing()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.'
            USING ERRCODE = '42501';
    END IF;

    DELETE FROM public.shared_locations
    WHERE user_id = auth.uid();
END;
$$;

REVOKE ALL ON FUNCTION public.start_my_location_sharing() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_my_location(DOUBLE PRECISION, DOUBLE PRECISION)
    FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.stop_my_location_sharing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_my_location_sharing() TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_my_location(DOUBLE PRECISION, DOUBLE PRECISION)
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.stop_my_location_sharing() TO authenticated;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'shared_locations'
    ) THEN
        IF NOT EXISTS (
            SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
        ) THEN
            RAISE EXCEPTION 'Supabase Realtime publication is unavailable.';
        END IF;
        ALTER PUBLICATION supabase_realtime ADD TABLE public.shared_locations;
    END IF;
END;
$$;
