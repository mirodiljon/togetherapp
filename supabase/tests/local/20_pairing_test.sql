-- Pairing from the invite code to the end of the pair.

DO $$
DECLARE
    v_code TEXT;
    v_new_code TEXT;
    v_request UUID;
    v_rival_request UUID;
    v_couple UUID;
    v_name TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['owner', 'guest', 'rival'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;

    -- The code ----------------------------------------------------------------
    PERFORM tests.as_user('owner');
    SELECT code INTO v_code FROM public.create_pair_invite();
    PERFORM tests.ok(v_code ~ '^[A-HJ-NP-Z2-9]{6}$', 'a code has six easy to read characters');
    PERFORM tests.fails_with(
        format('SELECT public.request_pairing(%L)', v_code),
        'invalid or expired', 'the own code cannot be used'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.pair_invites (owner_id, code, expires_at) VALUES (%L, ''AAAAAA'', NOW() + INTERVAL ''1 year'')',
               tests.uid('owner')),
        'a code cannot be written by hand'
    );
    PERFORM tests.refused(
        'SELECT code FROM public.pair_invites', 'nobody can read the codes from the table'
    );

    -- The request -------------------------------------------------------------
    PERFORM tests.as_user('guest');
    PERFORM tests.fails_with(
        'SELECT public.request_pairing(''AAAAAA'')', 'invalid or expired', 'a wrong code is refused'
    );
    v_request := public.request_pairing(' ' || LOWER(v_code) || ' ');
    PERFORM tests.ok(
        v_request IS NOT NULL, 'a right code sends a request, small letters and spaces included'
    );
    PERFORM tests.ok(
        public.request_pairing(v_code) = v_request, 'the same code sent twice is one request'
    );
    PERFORM tests.ok(
        NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = tests.uid('owner')),
        'knowing a code does not open the owner''s profile'
    );
    PERFORM tests.ok(
        (public.get_my_pairing_info() ->> 'is_paired') = 'false',
        'a request alone does not make a pair'
    );
    PERFORM tests.fails_with(
        format('SELECT public.approve_pair_request(%L)', v_request),
        'unavailable', 'the person who asked cannot approve it'
    );
    PERFORM tests.ok(
        NOT public.reject_pair_request(v_request), 'and cannot answer it either'
    );
    PERFORM tests.refused(
        format('UPDATE public.pair_requests SET status = ''approved'' WHERE id = %L', v_request),
        'a request cannot be changed directly'
    );

    -- Rejection, an old code and a second request -------------------------------
    PERFORM tests.as_user('rival');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.pair_requests) = 0,
        'a third person does not see the request'
    );
    v_rival_request := public.request_pairing(v_code);
    PERFORM tests.as_user('owner');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.list_pair_requests()) = 2,
        'the owner sees both open requests'
    );
    PERFORM tests.ok(public.reject_pair_request(v_rival_request), 'the owner can reject one');
    PERFORM tests.fails_with(
        format('SELECT public.approve_pair_request(%L)', v_rival_request),
        'unavailable', 'a rejected request cannot be approved'
    );
    SELECT code INTO v_new_code FROM public.create_pair_invite();
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.list_pair_requests()) = 0,
        'a new code closes the requests made with the old one'
    );
    PERFORM tests.as_user('guest');
    PERFORM tests.fails_with(
        format('SELECT public.request_pairing(%L)', v_code),
        'invalid or expired', 'the old code stops working'
    );
    v_request := public.request_pairing(v_new_code);
    PERFORM tests.as_admin();
    UPDATE public.pair_invites
    SET created_at = NOW() - INTERVAL '11 minutes', expires_at = NOW() - INTERVAL '1 minute'
    WHERE code = v_new_code;
    PERFORM tests.as_user('owner');
    PERFORM tests.fails_with(
        format('SELECT public.approve_pair_request(%L)', v_request),
        'invalid or expired', 'a request cannot be approved after its code has expired'
    );
    PERFORM tests.as_admin();
    UPDATE public.pair_invites SET expires_at = NOW() + INTERVAL '5 minutes' WHERE code = v_new_code;

    -- Approval ----------------------------------------------------------------
    PERFORM tests.as_user('rival');
    v_rival_request := public.request_pairing(v_new_code);
    PERFORM tests.as_user('owner');
    v_couple := public.approve_pair_request(v_request);
    PERFORM tests.ok(v_couple IS NOT NULL, 'the owner''s approval makes the pair');
    PERFORM tests.fails_with(
        format('SELECT public.approve_pair_request(%L)', v_request),
        'unavailable', 'the same request cannot be approved twice'
    );
    PERFORM tests.ok(
        (public.get_my_pairing_info() ->> 'partner_id')::UUID = tests.uid('guest')
        AND POSITION('+998' IN public.get_my_pairing_info()::TEXT) = 0,
        'pair details show the partner, without the phone number'
    );
    PERFORM tests.fails_with(
        'SELECT * FROM public.create_pair_invite()', 'already paired',
        'a paired person cannot invite a third one'
    );
    PERFORM tests.as_admin();
    PERFORM tests.ok(
        (SELECT status FROM public.pair_requests WHERE id = v_rival_request) = 'rejected',
        'the other open requests are closed'
    );
    PERFORM tests.fails_with(
        format('INSERT INTO public.couple_members (couple_id, user_id) VALUES (%L, %L)',
               v_couple, tests.uid('rival')),
        'more than two members', 'the database refuses a third member, even from an admin'
    );
    PERFORM tests.as_user('rival');
    PERFORM tests.fails_with(
        format('SELECT public.request_pairing(%L)', v_new_code),
        'invalid or expired', 'a used code no longer works'
    );

    -- The end of the pair needs both people -----------------------------------
    PERFORM tests.as_user('owner');
    INSERT INTO public.messages (couple_id, sender_id, content)
    VALUES (v_couple, tests.uid('owner'), 'Salom');
    PERFORM tests.ok(NOT public.request_pair_disconnect(), 'one person alone cannot end the pair');
    PERFORM tests.ok(NOT public.request_pair_disconnect(), 'asking twice does not count as two people');
    PERFORM tests.as_user('guest');
    PERFORM tests.ok(
        (public.get_my_pairing_info() ->> 'is_paired') = 'true'
        AND (public.get_pair_disconnect_status() ->> 'requested_by_partner') = 'true',
        'the pair still exists, and the partner is told about the wish'
    );
    PERFORM public.decline_pair_disconnect_request();
    PERFORM tests.as_user('owner');
    PERFORM tests.ok(NOT public.request_pair_disconnect(), 'after a refusal it starts from the beginning');
    PERFORM tests.as_user('guest');
    PERFORM tests.ok(public.request_pair_disconnect(), 'the pair ends when both agree');
    PERFORM tests.ok(
        (public.get_my_pairing_info() ->> 'is_paired') = 'false'
        AND (SELECT COUNT(*) FROM public.messages) = 0,
        'and what they shared is closed at once'
    );
    PERFORM tests.refused(
        format('SELECT public.finalize_pair_disconnect(%L)', v_couple),
        'a user cannot start the final clean-up'
    );
    PERFORM tests.as_admin();
END;
$$;
