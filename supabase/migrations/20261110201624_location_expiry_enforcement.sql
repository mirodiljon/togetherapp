-- Enforce automatic expiry of shared location coordinates.
-- Locations must not be permanently stored/tracked; coordinates expire if not refreshed.

ALTER TABLE public.shared_locations
    ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ;

-- Backfill: treat existing rows as expiring 5 minutes after last update.
UPDATE public.shared_locations
SET expires_at = updated_at + INTERVAL '5 minutes'
WHERE expires_at IS NULL;

ALTER TABLE public.shared_locations
    ALTER COLUMN expires_at SET NOT NULL;

CREATE INDEX IF NOT EXISTS shared_locations_expires_at_idx
    ON public.shared_locations (expires_at);

CREATE OR REPLACE FUNCTION public.cleanup_expired_shared_locations()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
    v_deleted INTEGER;
BEGIN
    DELETE FROM public.shared_locations
    WHERE expires_at <= now();
    GET DIAGNOSTICS v_deleted = ROW_COUNT;
    RETURN v_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_expired_shared_locations() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_shared_locations() TO service_role;

-- Hide expired rows from couple members even if cleanup has not yet run.
DROP POLICY IF EXISTS shared_locations_select_active_couple ON public.shared_locations;
CREATE POLICY shared_locations_select_active_couple
    ON public.shared_locations
    FOR SELECT TO authenticated
    USING (
        couple_id = public.get_my_couple_id()
        AND expires_at > now()
    );

CREATE OR REPLACE FUNCTION public.start_my_location_sharing()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.'
            USING ERRCODE = '42501';
    END IF;

    -- Enable sharing session without storing coordinates; session expires unless refreshed.
    INSERT INTO public.shared_locations (user_id, couple_id, latitude, longitude, updated_at, expires_at)
    VALUES (v_user_id, v_couple_id, NULL, NULL, now(), now() + INTERVAL '5 minutes')
    ON CONFLICT (user_id)
    DO UPDATE SET
        couple_id = EXCLUDED.couple_id,
        latitude = NULL,
        longitude = NULL,
        updated_at = now(),
        expires_at = now() + INTERVAL '5 minutes';
END;
$$;

CREATE OR REPLACE FUNCTION public.update_my_location(
    p_latitude DOUBLE PRECISION,
    p_longitude DOUBLE PRECISION
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    IF p_latitude IS NULL OR p_latitude NOT BETWEEN -90 AND 90
       OR p_longitude IS NULL OR p_longitude NOT BETWEEN -180 AND 180 THEN
        RAISE EXCEPTION 'Coordinates are outside the valid range.'
            USING ERRCODE = '22023';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.'
            USING ERRCODE = '42501';
    END IF;

    -- Remove any expired row so a stale session cannot be refreshed implicitly.
    DELETE FROM public.shared_locations
    WHERE user_id = auth.uid()
      AND expires_at <= now();

    UPDATE public.shared_locations
    SET latitude = p_latitude,
        longitude = p_longitude,
        updated_at = now(),
        expires_at = now() + INTERVAL '5 minutes'
    WHERE user_id = auth.uid()
      AND couple_id = v_couple_id
      AND expires_at > now();

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Location sharing has not been enabled or has expired.'
            USING ERRCODE = '42501';
    END IF;
END;
$$;