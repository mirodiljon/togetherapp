-- Sharing a location until the person stops it, also while the app is closed.
--
-- Until now every sharing ended after an hour, because the background part of
-- the app only had the sign-in of that hour. From now on a sharing has a key
-- of its own. With it the phone can do two things only: say where this person
-- is, and end the sharing. It reads nothing and touches no session.
--
-- Consent stays as it was: only the person can start it, their phone shows it
-- all the time, and the key dies with the sharing.
--
-- With the place the phone may also say how full its battery is, if the person
-- lets it (a switch in the app). It goes when the sharing ends.
--
-- Four new columns, one new table and new functions. No row is changed.

ALTER TABLE public.shared_locations
    -- The partner may see it too: "until stopped" is no secret.
    ADD COLUMN IF NOT EXISTS until_stopped boolean NOT NULL DEFAULT false,
    -- The phone lies still. It then sends its place every five minutes instead
    -- of every minute, and that place still counts as a fresh one.
    ADD COLUMN IF NOT EXISTS resting boolean NOT NULL DEFAULT false,
    -- Percent, and whether it is charging. Null: not shared.
    ADD COLUMN IF NOT EXISTS battery smallint CHECK (battery BETWEEN 0 AND 100),
    ADD COLUMN IF NOT EXISTS charging boolean;

CREATE TABLE IF NOT EXISTS public.location_sharing_keys (
    -- Ending the sharing in any way deletes its row, and the key with it.
    user_id uuid PRIMARY KEY REFERENCES public.shared_locations (user_id) ON DELETE CASCADE,
    -- Only a fingerprint of the key is kept. The key itself is on the phone.
    key_hash text NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now()
);

-- No rule opens the table: the functions are the only way in.
ALTER TABLE public.location_sharing_keys ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.location_sharing_keys FROM PUBLIC, anon, authenticated;

-- How long a place stays visible without a new one. An hour's sharing counts
-- from its start. One without an end counts from the last sign of life, so a
-- phone that is lost or empty disappears from the map after a day.
CREATE OR REPLACE FUNCTION public.location_visible_until(p_until_stopped boolean) RETURNS timestamptz
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$ SELECT now() + CASE WHEN p_until_stopped THEN INTERVAL '1 day' ELSE INTERVAL '1 hour' END $function$;

-- Turns my sharing on and returns its key. A sharing that was already on, here
-- or on another phone, is replaced: its key stops working.
CREATE OR REPLACE FUNCTION public.start_location_sharing(p_until_stopped boolean) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
    v_until_stopped BOOLEAN := COALESCE(p_until_stopped, false);
    -- 244 random bits: it cannot be guessed.
    v_key TEXT := replace(gen_random_uuid()::TEXT || gen_random_uuid()::TEXT, '-', '');
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Sign in first.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    INSERT INTO public.shared_locations (user_id, couple_id, updated_at, sharing_expires_at, until_stopped)
    VALUES (v_user_id, v_couple_id, now(), public.location_visible_until(v_until_stopped), v_until_stopped)
    ON CONFLICT (user_id) DO UPDATE SET
        couple_id = EXCLUDED.couple_id, latitude = NULL, longitude = NULL, resting = false, battery = NULL, charging = NULL,
        updated_at = now(), sharing_expires_at = EXCLUDED.sharing_expires_at, until_stopped = EXCLUDED.until_stopped;
    INSERT INTO public.location_sharing_keys (user_id, key_hash)
    VALUES (v_user_id, public.notification_key_hash(v_key))
    ON CONFLICT (user_id) DO UPDATE SET key_hash = EXCLUDED.key_hash, created_at = now();
    RETURN v_key;
END;
$function$;

-- What the phone sends in the background, without a sign-in. False means that
-- this sharing is over, and that the phone must stop looking for its position.
CREATE OR REPLACE FUNCTION public.share_location_with_key(
    p_key text, p_latitude double precision, p_longitude double precision, p_resting boolean DEFAULT false,
    p_battery integer DEFAULT NULL, p_charging boolean DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF p_latitude IS NULL OR p_latitude NOT BETWEEN -90 AND 90
       OR p_longitude IS NULL OR p_longitude NOT BETWEEN -180 AND 180 THEN
        RAISE EXCEPTION 'Coordinates are outside the valid range.' USING ERRCODE = '22023';
    END IF;
    UPDATE public.shared_locations AS place
    SET latitude = p_latitude, longitude = p_longitude, resting = COALESCE(p_resting, false), updated_at = now(),
        -- A phone that reports nonsense about its battery still has a place.
        battery = CASE WHEN p_battery BETWEEN 0 AND 100 THEN p_battery END,
        charging = CASE WHEN p_battery BETWEEN 0 AND 100 THEN COALESCE(p_charging, false) END,
        sharing_expires_at = CASE WHEN place.until_stopped
            THEN public.location_visible_until(true) ELSE place.sharing_expires_at END
    FROM public.location_sharing_keys AS k, public.couples AS c, public.couple_members AS cm
    WHERE k.key_hash = public.notification_key_hash(p_key) AND place.user_id = k.user_id
      AND c.id = place.couple_id AND c.status = 'active'
      AND cm.couple_id = c.id AND cm.user_id = place.user_id
      -- An hour is an hour. Without an end, a phone may come back after days
      -- without a network: the person has not stopped it.
      AND (place.until_stopped OR place.sharing_expires_at > now());
    RETURN FOUND;
END;
$function$;

-- The "Stop" button of the notification. False when it was over already.
CREATE OR REPLACE FUNCTION public.stop_location_sharing_with_key(p_key text) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    DELETE FROM public.shared_locations AS place USING public.location_sharing_keys AS k
    WHERE k.key_hash = public.notification_key_hash(p_key) AND place.user_id = k.user_id;
    RETURN FOUND;
END;
$function$;

-- Used by versions of the app from before this file: always one hour. New here
-- is only that it ends a sharing without an end, wherever that was started.
CREATE OR REPLACE FUNCTION public.start_my_location_sharing() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    INSERT INTO public.shared_locations (user_id, couple_id, updated_at, sharing_expires_at)
    VALUES (v_user_id, v_couple_id, now(), now() + interval '1 hour')
    ON CONFLICT (user_id) DO UPDATE SET
        couple_id = EXCLUDED.couple_id, latitude = NULL, longitude = NULL, until_stopped = false, resting = false,
        battery = NULL, charging = NULL, sharing_expires_at = now() + interval '1 hour', updated_at = now();
    DELETE FROM public.location_sharing_keys WHERE user_id = v_user_id;
END;
$function$;

-- The app asks what the server can do. One new name in the list.
CREATE OR REPLACE FUNCTION public.get_server_features() RETURNS text[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT array_remove(ARRAY[
        CASE WHEN to_regclass('public.daily_answers') IS NOT NULL THEN 'daily_question' END,
        CASE WHEN to_regclass('public.important_dates') IS NOT NULL THEN 'important_dates' END,
        CASE WHEN to_regprocedure('public.send_thinking_of_you()') IS NOT NULL THEN 'thinking_of_you' END,
        CASE WHEN to_regclass('public.notification_devices') IS NOT NULL THEN 'closed_notifications' END,
        CASE WHEN EXISTS (
            SELECT 1 FROM pg_attribute
            WHERE attrelid = 'public.messages'::regclass AND attname = 'media_duration_ms' AND NOT attisdropped
        ) THEN 'voice_messages' END,
        CASE WHEN to_regclass('public.wishes') IS NOT NULL THEN 'wish_list' END,
        CASE WHEN to_regprocedure('public.start_location_sharing(boolean)') IS NOT NULL
            THEN 'location_until_stopped' END
    ], NULL);
$function$;

REVOKE ALL ON FUNCTION public.location_visible_until(boolean), public.start_location_sharing(boolean),
    public.share_location_with_key(text, double precision, double precision, boolean, integer, boolean),
    public.stop_location_sharing_with_key(text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.start_location_sharing(boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.share_location_with_key(text, double precision, double precision, boolean, integer, boolean),
    public.stop_location_sharing_with_key(text) TO anon, authenticated;
