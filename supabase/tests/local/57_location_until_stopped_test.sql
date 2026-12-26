-- Sharing a location without an end: only by the person's own word, only for
-- the partner, and over at once when it is stopped.

DO $$
DECLARE
    v_name TEXT;
    v_pair UUID;
    v_key TEXT;
    v_second TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['lo_a', 'lo_b', 'lo_c', 'lo_d', 'lo_e'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    v_pair := tests.make_pair('lo_a', 'lo_b');
    PERFORM tests.make_pair('lo_c', 'lo_d');

    PERFORM tests.as_visitor();
    PERFORM tests.refused('SELECT public.start_location_sharing(true)', 'a visitor cannot start sharing');
    PERFORM tests.as_user('lo_e');
    PERFORM tests.refused('SELECT public.start_location_sharing(true)', 'nor can somebody without a partner');

    PERFORM tests.as_user('lo_a');
    PERFORM tests.ok('location_until_stopped' = ANY (public.get_server_features()), 'the app is told that the server can do it');
    v_key := public.start_location_sharing(true);
    PERFORM tests.ok(length(v_key) = 64, 'a sharing gets a long random key');
    PERFORM tests.refused('SELECT * FROM public.location_sharing_keys', 'the keys cannot be read');
    PERFORM tests.refused('SELECT public.location_visible_until(true)', 'the inner function cannot be called');
    PERFORM tests.as_admin();
    PERFORM tests.ok((SELECT key_hash <> v_key FROM public.location_sharing_keys WHERE user_id = tests.uid('lo_a')),
        'the server keeps only a fingerprint of the key');

    -- The phone sends without a sign-in.
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.share_location_with_key(v_key, 41.3, 69.2), 'the key moves the pin');
    PERFORM tests.ok(NOT public.share_location_with_key(repeat('0', 64), 1, 1), 'a made-up key does nothing');
    PERFORM tests.ok(NOT public.share_location_with_key(NULL, 1, 1), 'and neither does no key');
    BEGIN
        PERFORM public.share_location_with_key(v_key, 91, 0);
        RAISE EXCEPTION 'NOT OK - an impossible place was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN
        PERFORM tests.ok(true, 'an impossible place is refused');
    END;
    PERFORM tests.refused('SELECT * FROM public.shared_locations', 'a visitor reads no location');

    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT latitude = 41.3 AND until_stopped AND sharing_expires_at = now() + INTERVAL '1 day'
                      FROM public.shared_locations), 'the partner sees the place, and that it has no end');
    PERFORM tests.ok((SELECT NOT resting FROM public.shared_locations), 'and that the phone is on the move');
    PERFORM tests.as_visitor();
    PERFORM public.share_location_with_key(v_key, 41.3, 69.2, true);
    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT resting AND battery IS NULL FROM public.shared_locations), 'or that it lies still');
    PERFORM tests.as_visitor();
    PERFORM public.share_location_with_key(v_key, 41.3, 69.2, true, 17, true);
    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT battery = 17 AND charging FROM public.shared_locations), 'and how full its battery is');
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.share_location_with_key(v_key, 41.3, 69.2, true, 140, true), 'a wrong battery does not stop the place');
    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT battery IS NULL AND charging IS NULL FROM public.shared_locations), 'and is left out');
    PERFORM tests.as_user('lo_c');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.shared_locations) = 0, 'another pair sees nothing');

    -- A phone without a network for two days: hidden meanwhile, back after.
    PERFORM tests.as_admin();
    UPDATE public.shared_locations SET sharing_expires_at = now() - INTERVAL '1 day' WHERE user_id = tests.uid('lo_a');
    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.shared_locations) = 0, 'a phone that is silent for a day disappears');
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.share_location_with_key(v_key, 41.4, 69.3), 'and comes back when it has a network again');
    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT latitude FROM public.shared_locations) = 41.4, 'with its new place');

    -- Another phone of the same person takes over.
    PERFORM tests.as_user('lo_a');
    v_second := public.start_location_sharing(true);
    PERFORM tests.ok((SELECT latitude IS NULL AND NOT resting FROM public.shared_locations), 'a new start forgets the old place');
    PERFORM tests.as_visitor();
    PERFORM tests.ok(NOT public.share_location_with_key(v_key, 1, 1), 'the first phone is told that it is over');
    PERFORM tests.ok(public.share_location_with_key(v_second, 41.5, 69.4), 'the second one shares');
    PERFORM tests.ok(NOT public.stop_location_sharing_with_key(v_key), 'the old key cannot stop it either');

    -- Stopping, from the app and from the notification.
    PERFORM tests.as_user('lo_a');
    PERFORM public.stop_my_location_sharing();
    PERFORM tests.as_visitor();
    PERFORM tests.ok(NOT public.share_location_with_key(v_second, 1, 1), 'after "Stop" the key is dead');
    PERFORM tests.as_admin();
    PERFORM tests.ok((SELECT COUNT(*) FROM public.location_sharing_keys) = 0, 'and gone from the server');
    PERFORM tests.as_user('lo_a');
    v_key := public.start_location_sharing(true);
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.stop_location_sharing_with_key(v_key), 'the notification can stop it without a sign-in');
    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.shared_locations) = 0, 'and nothing is left to see');

    -- One hour stays one hour.
    PERFORM tests.as_user('lo_a');
    v_key := public.start_location_sharing(false);
    PERFORM tests.as_visitor();
    PERFORM tests.ok(public.share_location_with_key(v_key, 41.3, 69.2), 'an hour works with a key as well');
    PERFORM tests.as_user('lo_b');
    PERFORM tests.ok((SELECT NOT until_stopped AND sharing_expires_at = now() + INTERVAL '1 hour'
                      FROM public.shared_locations), 'and a new place does not make it longer');
    PERFORM tests.as_admin();
    UPDATE public.shared_locations SET sharing_expires_at = now() WHERE user_id = tests.uid('lo_a');
    PERFORM tests.as_visitor();
    PERFORM tests.ok(NOT public.share_location_with_key(v_key, 1, 1), 'after the hour the key is refused');

    -- An older version of the app on a second phone.
    PERFORM tests.as_user('lo_a');
    v_key := public.start_location_sharing(true);
    PERFORM public.start_my_location_sharing();
    PERFORM public.update_my_location(41.6, 69.5);
    PERFORM tests.ok((SELECT NOT until_stopped AND sharing_expires_at = now() + INTERVAL '1 hour'
                      FROM public.shared_locations), 'the old start still means one hour');
    PERFORM tests.as_visitor();
    PERFORM tests.ok(NOT public.share_location_with_key(v_key, 1, 1), 'and ends the sharing without an end');

    -- The end of the pair is the end of the sharing.
    PERFORM tests.as_user('lo_a');
    v_key := public.start_location_sharing(true);
    PERFORM tests.as_admin();
    UPDATE public.couples SET status = 'disconnecting' WHERE id = v_pair;
    PERFORM tests.as_visitor();
    PERFORM tests.ok(NOT public.share_location_with_key(v_key, 1, 1), 'an ended pair gets no more places');
    PERFORM tests.as_admin();
    DELETE FROM public.couples WHERE id = v_pair;
    PERFORM tests.ok((SELECT COUNT(*) FROM public.location_sharing_keys) = 0, 'and its keys go with it');
END;
$$;
