-- "Seni o'yladim": reaches only the partner, and cannot be used to pester.

DO $$
DECLARE
    v_name TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['oy_a', 'oy_b', 'oy_c', 'oy_d', 'oy_yolgiz'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    PERFORM tests.make_pair('oy_a', 'oy_b');
    PERFORM tests.make_pair('oy_c', 'oy_d');

    PERFORM tests.as_user('oy_yolgiz');
    PERFORM tests.fails_with('SELECT public.send_thinking_of_you()', 'active couple',
        'a person without a partner has nobody to send it to');

    PERFORM tests.as_user('oy_a');
    PERFORM tests.ok('thinking_of_you' = ANY (public.get_server_features()), 'the server says that it has it');
    PERFORM public.send_thinking_of_you();
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications) = 0, 'the sender gets nothing');
    PERFORM tests.fails_with('SELECT public.send_thinking_of_you()', 'wait half a minute',
        'a second tap right after is refused');

    PERFORM tests.as_user('oy_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications WHERE kind = 'thinking') = 1,
        'the partner gets it once');
    PERFORM public.send_thinking_of_you();
    PERFORM tests.as_user('oy_c');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications) = 0, 'another pair sees nothing of it');

    PERFORM tests.as_admin();
    UPDATE public.app_notifications SET created_at = now() - INTERVAL '31 seconds'
    WHERE actor_id = tests.uid('oy_a') AND kind = 'thinking';
    PERFORM tests.as_user('oy_a');
    PERFORM public.send_thinking_of_you();
    PERFORM tests.as_user('oy_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications WHERE kind = 'thinking') = 2,
        'half a minute later it works again');

    PERFORM tests.as_admin();
    INSERT INTO public.app_notifications (couple_id, recipient_id, actor_id, kind, reference_id, created_at)
    SELECT cm.couple_id, tests.uid('oy_b'), tests.uid('oy_a'), 'thinking', gen_random_uuid(), now() - INTERVAL '1 hour'
    FROM public.couple_members AS cm, generate_series(1, 48)
    WHERE cm.user_id = tests.uid('oy_a');
    UPDATE public.app_notifications SET created_at = now() - INTERVAL '1 hour'
    WHERE actor_id = tests.uid('oy_a') AND kind = 'thinking';
    PERFORM tests.as_user('oy_a');
    PERFORM tests.fails_with('SELECT public.send_thinking_of_you()', 'daily limit', 'fifty in a day are enough');
    PERFORM tests.as_admin();
    UPDATE public.app_notifications SET created_at = now() - INTERVAL '25 hours'
    WHERE actor_id = tests.uid('oy_a') AND kind = 'thinking';
    PERFORM tests.as_user('oy_a');
    PERFORM public.send_thinking_of_you();
    PERFORM tests.ok(TRUE, 'the next day it works again');
END;
$$;
