-- Notifications while the app is closed.
--
-- A phone that asks for them gets a key of its own. With that key it can ask
-- one thing only: how many new things of each kind are waiting. No text, no
-- name and no sign-in goes through it, so the phone can ask in the background
-- without touching the person's session.
--
-- Only one new table and new functions are added.

CREATE TABLE IF NOT EXISTS public.notification_devices (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
    -- Only a fingerprint of the key is kept. The key itself is on the phone.
    key_hash text NOT NULL UNIQUE,
    -- What this phone wants to hear about.
    kinds text[] NOT NULL DEFAULT '{}',
    -- Filled only when instant push messages are set up.
    push_token text UNIQUE CHECK (length(push_token) <= 4096),
    -- Everything up to here has been told already.
    last_notified_at timestamptz NOT NULL DEFAULT now(),
    last_checked_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS notification_devices_user_idx ON public.notification_devices (user_id);

-- No rule opens the table: the functions are the only way in.
ALTER TABLE public.notification_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notification_devices FROM PUBLIC, anon, authenticated;

-- internal
CREATE OR REPLACE FUNCTION public.notification_key_hash(p_key text) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$ SELECT encode(sha256(convert_to(p_key, 'UTF8')), 'hex') $function$;

-- Adds this phone, or updates it when p_key is one it got before. Returns the
-- key to use from now on.
CREATE OR REPLACE FUNCTION public.register_notification_device(
    p_kinds text[], p_key text DEFAULT NULL, p_push_token text DEFAULT NULL
) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_key TEXT := p_key;
    v_kinds TEXT[];
    v_push_token TEXT := NULLIF(p_push_token, '');
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Sign in first.' USING ERRCODE = '42501';
    END IF;
    SELECT COALESCE(array_agg(DISTINCT kind), '{}') INTO v_kinds
    FROM unnest(p_kinds) AS kind
    WHERE kind = ANY (ARRAY['message', 'diary', 'question', 'date', 'thinking', 'wish']);

    -- One push address belongs to one phone, whoever is signed in on it.
    UPDATE public.notification_devices SET push_token = NULL
    WHERE push_token = v_push_token
      AND (user_id, key_hash) IS DISTINCT FROM (v_user_id, public.notification_key_hash(v_key));

    UPDATE public.notification_devices
    SET kinds = v_kinds, push_token = v_push_token, updated_at = now()
    WHERE user_id = v_user_id AND key_hash = public.notification_key_hash(v_key);
    IF FOUND THEN
        RETURN v_key;
    END IF;

    -- 244 random bits: it cannot be guessed.
    v_key := replace(gen_random_uuid()::TEXT || gen_random_uuid()::TEXT, '-', '');
    INSERT INTO public.notification_devices (user_id, key_hash, kinds, push_token)
    VALUES (v_user_id, public.notification_key_hash(v_key), v_kinds, v_push_token);

    -- Phones that were replaced or wiped don't pile up: this one and the four
    -- that asked last stay.
    DELETE FROM public.notification_devices
    WHERE id IN (
        SELECT id FROM public.notification_devices
        WHERE user_id = v_user_id AND key_hash <> public.notification_key_hash(v_key)
        ORDER BY GREATEST(updated_at, last_checked_at) DESC, id
        OFFSET 4
    );
    RETURN v_key;
END;
$function$;

CREATE OR REPLACE FUNCTION public.remove_notification_device(p_key text) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
    DELETE FROM public.notification_devices
    WHERE user_id = auth.uid() AND key_hash = public.notification_key_hash(p_key);
$function$;

-- internal: what one person has not read yet, of the kinds they want. Nothing
-- while their app is open, because then they see it there.
CREATE OR REPLACE FUNCTION public.waiting_notifications(p_user_id uuid, p_kinds text[])
RETURNS TABLE (kind text, total bigint, latest timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT n.kind, COUNT(*), MAX(n.created_at)
    FROM public.app_notifications AS n
    JOIN public.couple_members AS cm ON cm.couple_id = n.couple_id AND cm.user_id = n.recipient_id
    JOIN public.couples AS c ON c.id = n.couple_id AND c.status = 'active'
    WHERE n.recipient_id = p_user_id AND n.read_at IS NULL AND n.kind = ANY (p_kinds)
      AND NOT EXISTS (
          SELECT 1 FROM public.couple_presence AS here
          WHERE here.user_id = p_user_id AND here.last_seen_at > now() - INTERVAL '40 seconds'
      )
    GROUP BY n.kind;
$function$;

-- What a phone asks in the background, without a sign-in. Null means that the
-- key is not known any more. Otherwise a list of {"kind", "count"} with the
-- kinds that have something new since the last time.
CREATE OR REPLACE FUNCTION public.check_notifications(p_key text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_device public.notification_devices;
    v_news JSONB;
    v_latest TIMESTAMPTZ;
BEGIN
    -- The lock keeps two checks at the same moment from telling it twice.
    SELECT * INTO v_device FROM public.notification_devices
    WHERE key_hash = public.notification_key_hash(p_key) FOR UPDATE;
    IF NOT FOUND THEN
        RETURN NULL;
    END IF;
    SELECT jsonb_agg(jsonb_build_object('kind', w.kind, 'count', w.total) ORDER BY w.latest DESC), MAX(w.latest)
    INTO v_news, v_latest
    FROM public.waiting_notifications(v_device.user_id, v_device.kinds) AS w
    WHERE w.latest > v_device.last_notified_at;
    UPDATE public.notification_devices
    SET last_checked_at = now(), last_notified_at = GREATEST(last_notified_at, v_latest)
    WHERE id = v_device.id;
    RETURN COALESCE(v_news, '[]'::JSONB);
END;
$function$;

-- For the push service only: the phones to wake for one notification.
CREATE OR REPLACE FUNCTION public.push_tokens_for(p_notification_id uuid) RETURNS SETOF text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT d.push_token
    FROM public.app_notifications AS n
    JOIN public.notification_devices AS d ON d.user_id = n.recipient_id
    WHERE n.id = p_notification_id AND d.push_token IS NOT NULL
      AND EXISTS (
          SELECT 1 FROM public.waiting_notifications(d.user_id, d.kinds) AS w WHERE w.kind = n.kind
      );
$function$;

CREATE OR REPLACE FUNCTION public.forget_push_token(p_push_token text) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    UPDATE public.notification_devices SET push_token = NULL WHERE push_token = p_push_token;
$function$;

REVOKE ALL ON FUNCTION public.notification_key_hash(text), public.register_notification_device(text[], text, text),
    public.remove_notification_device(text), public.waiting_notifications(uuid, text[]),
    public.check_notifications(text), public.push_tokens_for(uuid), public.forget_push_token(text)
    FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.register_notification_device(text[], text, text),
    public.remove_notification_device(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_notifications(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.push_tokens_for(uuid), public.forget_push_token(text) TO service_role;
