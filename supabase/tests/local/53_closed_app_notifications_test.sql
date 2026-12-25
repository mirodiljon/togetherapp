-- Notifications while the app is closed: a phone's key opens a count and
-- nothing else.

DO $$
DECLARE
    v_name TEXT;
    v_pair UUID;
    v_key TEXT;
    v_other TEXT;
    v_note UUID;
    v_result JSONB;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['qo_a', 'qo_b', 'qo_c', 'qo_d'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    v_pair := tests.make_pair('qo_a', 'qo_b');
    PERFORM tests.make_pair('qo_c', 'qo_d');

    PERFORM tests.as_user('qo_b');
    v_key := public.register_notification_device(ARRAY['message', 'thinking', 'nimadir']);
    PERFORM tests.ok(length(v_key) = 64, 'a phone gets a long random key');
    PERFORM tests.ok(public.register_notification_device(ARRAY['message', 'diary'], v_key) = v_key,
        'asking again with the key keeps it');
    PERFORM tests.refused('SELECT * FROM public.notification_devices', 'the list of phones cannot be read');
    PERFORM tests.refused(format('SELECT * FROM public.waiting_notifications(%L, ARRAY[''message''])', tests.uid('qo_a')),
        'the inner function cannot be called from the app');
    PERFORM tests.refused(format('SELECT public.push_tokens_for(%L)', gen_random_uuid()),
        'push addresses cannot be read from the app');

    PERFORM tests.as_admin();
    PERFORM tests.ok((SELECT kinds = ARRAY['diary', 'message'] AND key_hash <> v_key
                      FROM public.notification_devices WHERE user_id = tests.uid('qo_b')),
        'the server keeps the wanted kinds and only a fingerprint of the key');

    -- The check itself runs without a sign-in.
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.check_notifications(v_key) = '[]'::JSONB, 'nothing is waiting at first');
    PERFORM tests.ok(public.check_notifications(repeat('0', 64)) IS NULL, 'a made-up key opens nothing');
    PERFORM tests.ok(public.check_notifications(NULL) IS NULL, 'and no key opens nothing either');
    PERFORM tests.refused('SELECT public.register_notification_device(ARRAY[''message''])',
        'a visitor cannot get a key');

    -- now() stands still inside a test, so the phone's last check is set back.
    PERFORM tests.as_admin();
    UPDATE public.notification_devices SET last_notified_at = now() - INTERVAL '10 minutes';
    INSERT INTO public.app_notifications (couple_id, recipient_id, actor_id, kind, reference_id, created_at)
    VALUES (v_pair, tests.uid('qo_b'), tests.uid('qo_a'), 'message', gen_random_uuid(), now() - INTERVAL '3 minutes'),
           (v_pair, tests.uid('qo_b'), tests.uid('qo_a'), 'message', gen_random_uuid(), now() - INTERVAL '2 minutes'),
           (v_pair, tests.uid('qo_b'), tests.uid('qo_a'), 'thinking', gen_random_uuid(), now() - INTERVAL '2 minutes'),
           (v_pair, tests.uid('qo_a'), tests.uid('qo_b'), 'message', gen_random_uuid(), now() - INTERVAL '2 minutes');

    INSERT INTO public.couple_presence (user_id, couple_id, last_seen_at) VALUES (tests.uid('qo_b'), v_pair, now());
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.check_notifications(v_key) = '[]'::JSONB, 'nothing is told while the app is open');
    PERFORM tests.as_admin();
    DELETE FROM public.couple_presence WHERE user_id = tests.uid('qo_b');

    PERFORM tests.as_visitor();
    v_result := public.check_notifications(v_key);
    PERFORM tests.ok(v_result = '[{"kind": "message", "count": 2}]'::JSONB,
        'the phone learns how many of a wanted kind are waiting, and nothing more');
    PERFORM tests.ok(public.check_notifications(v_key) = '[]'::JSONB, 'the same news is not told twice');

    PERFORM tests.as_admin();
    INSERT INTO public.app_notifications (couple_id, recipient_id, actor_id, kind, reference_id, created_at)
    VALUES (v_pair, tests.uid('qo_b'), tests.uid('qo_a'), 'message', gen_random_uuid(), now() - INTERVAL '1 minute')
    RETURNING id INTO v_note;
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.check_notifications(v_key) = '[{"kind": "message", "count": 3}]'::JSONB,
        'one more counts together with those not read yet');

    -- Push addresses.
    PERFORM tests.as_user('qo_b');
    PERFORM public.register_notification_device(ARRAY['message'], v_key, 'manzil-1');
    PERFORM tests.as_admin();
    PERFORM tests.ok((SELECT array_agg(t) FROM public.push_tokens_for(v_note) AS t) = ARRAY['manzil-1'],
        'the push service finds the phone of the person it is for');
    PERFORM tests.as_user('qo_b');
    PERFORM public.register_notification_device(ARRAY['diary'], v_key, 'manzil-1');
    PERFORM tests.as_admin();
    PERFORM tests.ok(NOT EXISTS (SELECT 1 FROM public.push_tokens_for(v_note)), 'but not for a kind that is switched off');

    -- The phone is handed over: another person signs in on it.
    PERFORM tests.as_user('qo_c');
    v_other := public.register_notification_device(ARRAY['message'], v_key, 'manzil-1');
    PERFORM tests.ok(v_other <> v_key, 'another person on the same phone gets a key of their own');
    PERFORM tests.as_admin();
    PERFORM tests.ok((SELECT push_token IS NULL FROM public.notification_devices WHERE user_id = tests.uid('qo_b')),
        'and the push address moves with the phone');
    PERFORM tests.as_user('qo_c');
    PERFORM public.remove_notification_device(v_key);
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.check_notifications(v_key) IS NOT NULL, 'one person cannot remove the other''s phone');
    PERFORM tests.as_user('qo_b');
    PERFORM public.remove_notification_device(v_key);
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.check_notifications(v_key) IS NULL, 'a removed phone learns nothing any more');

    PERFORM tests.as_user('qo_b');
    FOR i IN 1..7 LOOP
        v_key := public.register_notification_device(ARRAY['message']);
    END LOOP;
    PERFORM tests.as_admin();
    PERFORM tests.ok((SELECT COUNT(*) FROM public.notification_devices WHERE user_id = tests.uid('qo_b')) = 5,
        'old phones do not pile up');
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.check_notifications(v_key) IS NOT NULL, 'and the newest one is kept');

    -- An ended pair.
    PERFORM tests.as_admin();
    UPDATE public.notification_devices SET last_notified_at = now() - INTERVAL '1 day';
    UPDATE public.couples SET status = 'disconnecting' WHERE id = v_pair;
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.check_notifications(v_key) = '[]'::JSONB, 'an ended pair sends no more news');
END;
$$;
