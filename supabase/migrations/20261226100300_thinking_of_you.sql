-- "Seni o'yladim": one tap tells the partner "I am thinking of you", and the
-- partner's phone vibrates. It is stored as an ordinary notification, so there
-- is no new table. Only one function and one index are added.
--
-- The limits are kept here and not only in the app: half a minute between two
-- taps, and at most fifty in a day.

CREATE INDEX IF NOT EXISTS app_notifications_thinking_idx
    ON public.app_notifications (actor_id, created_at) WHERE kind = 'thinking';

CREATE OR REPLACE FUNCTION public.send_thinking_of_you() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID := public.get_my_couple_id();
    v_just_now INTEGER;
    v_today INTEGER;
BEGIN
    IF v_user_id IS NULL OR v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    -- Two taps at the same moment wait for each other, so both are counted.
    PERFORM pg_advisory_xact_lock(hashtextextended('thinking:' || v_user_id, 0));
    SELECT COUNT(*) FILTER (WHERE created_at > now() - INTERVAL '30 seconds'), COUNT(*)
    INTO v_just_now, v_today
    FROM public.app_notifications
    WHERE actor_id = v_user_id AND kind = 'thinking' AND created_at > now() - INTERVAL '1 day';
    IF v_just_now > 0 THEN
        RAISE EXCEPTION 'It was sent just now, wait half a minute.' USING ERRCODE = '54000';
    END IF;
    IF v_today >= 50 THEN
        RAISE EXCEPTION 'The daily limit is reached.' USING ERRCODE = '54000';
    END IF;
    PERFORM public.enqueue_partner_notification(v_couple_id, v_user_id, 'thinking', gen_random_uuid());
END;
$function$;

REVOKE ALL ON FUNCTION public.send_thinking_of_you() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.send_thinking_of_you() TO authenticated;
