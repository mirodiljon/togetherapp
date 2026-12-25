BEGIN;

-------------------------------------------------------------------------------
-- 0. Setup as postgres (superuser) -- RLS is bypassed for these writes.
-------------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_user_meta_data, raw_app_meta_data, created_at, updated_at)
VALUES
    ('11111111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 'user_a@example.com', 'dummy-password-hash', now(),
     '{"display_name":"User A"}'::jsonb, '{"provider":"email","providers":["email"]}'::jsonb, now(), now()),
    ('22222222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 'user_b@example.com', 'dummy-password-hash', now(),
     '{"display_name":"User B"}'::jsonb, '{"provider":"email","providers":["email"]}'::jsonb, now(), now()),
    ('33333333-3333-3333-3333-333333333333', 'authenticated', 'authenticated', 'user_c@example.com', 'dummy-password-hash', now(),
     '{"display_name":"User C"}'::jsonb, '{"provider":"email","providers":["email"]}'::jsonb, now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.couples (id) VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa') ON CONFLICT (id) DO NOTHING;

INSERT INTO public.couple_members (couple_id, user_id)
VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111'),
       ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '22222222-2222-2222-2222-222222222222')
ON CONFLICT DO NOTHING;

INSERT INTO public.messages (couple_id, sender_id, content, media_type)
VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'hello from user a', 'text'),
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'hello again from user a', 'text');

INSERT INTO public.app_notifications (couple_id, recipient_id, actor_id, kind, reference_id)
VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', 'message', '00000000-0000-0000-0000-000000000001'),
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', 'diary',    '00000000-0000-0000-0000-000000000002'),
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '22222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'message', '00000000-0000-0000-0000-000000000003');

INSERT INTO storage.objects (bucket_id, name, owner, metadata, version)
VALUES
    ('avatars', '11111111-1111-1111-1111-111111111111/avatar_1.jpg', '11111111-1111-1111-1111-111111111111', '{}'::jsonb, 1),
    ('avatars', '22222222-2222-2222-2222-222222222222/avatar_1.jpg', '22222222-2222-2222-2222-222222222222', '{}'::jsonb, 1),
    ('avatars', '33333333-3333-3333-3333-333333333333/avatar_1.jpg', '33333333-3333-3333-3333-333333333333', '{}'::jsonb, 1);

SELECT '1..7';

-------------------------------------------------------------------------------
-- Run all RLS assertions as an authenticated user (RLS enforced).
-------------------------------------------------------------------------------
SET ROLE authenticated;

-------------------------------------------------------------------------------
-- TEST 1: User A (sub=user_a) sees both couple members (2 rows)
-------------------------------------------------------------------------------
SET LOCAL request.jwt.claims = '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';
SELECT CASE WHEN (SELECT COUNT(*) FROM public.couple_members) = 2
    THEN 'ok 1 - User A sees exactly 2 couple_members rows'
    ELSE 'not ok 1 - User A sees exactly 2 couple_members rows' END;

-------------------------------------------------------------------------------
-- TEST 2: User C (sub=user_c) sees 0 couple_members rows
-------------------------------------------------------------------------------
SET LOCAL request.jwt.claims = '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
SELECT CASE WHEN (SELECT COUNT(*) FROM public.couple_members) = 0
    THEN 'ok 2 - User C sees 0 couple_members rows'
    ELSE 'not ok 2 - User C sees 0 couple_members rows' END;

-------------------------------------------------------------------------------
-- TEST 3: User C sees 0 rows in couples table
-------------------------------------------------------------------------------
SELECT CASE WHEN (SELECT COUNT(*) FROM public.couples) = 0
    THEN 'ok 3 - User C sees 0 couples rows'
    ELSE 'not ok 3 - User C sees 0 couples rows' END;

-------------------------------------------------------------------------------
-- TEST 4: Trigger blocks 3rd member insertion.
-- Run as postgres so the insert reaches the SECURITY DEFINER trigger.
-------------------------------------------------------------------------------
RESET ROLE;
DO $$
DECLARE v_blocked BOOLEAN := FALSE;
BEGIN
    BEGIN
        INSERT INTO public.couple_members (couple_id, user_id)
        VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333');
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE '%A couple cannot have more than two members%' THEN
            v_blocked := TRUE;
        END IF;
    END;
    PERFORM set_config('tap.t4', CASE WHEN v_blocked THEN 'ok' ELSE 'not ok' END, true);
END $$;
SET ROLE authenticated;
SELECT CASE WHEN current_setting('tap.t4') = 'ok'
    THEN 'ok 4 - Trigger blocks 3rd member insertion'
    ELSE 'not ok 4 - Trigger blocks 3rd member insertion' END;

-------------------------------------------------------------------------------
-- TEST 5: Messages RLS -- User A sees 2 messages, User C sees 0
-------------------------------------------------------------------------------
DO $$
DECLARE v_a INT; v_c INT;
BEGIN
    PERFORM set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
    SELECT COUNT(*) INTO v_a FROM public.messages
    WHERE couple_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

    PERFORM set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
    SELECT COUNT(*) INTO v_c FROM public.messages
    WHERE couple_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

    PERFORM set_config('tap.t5', CASE WHEN v_a = 2 AND v_c = 0 THEN 'ok' ELSE 'not ok' END, true);
END $$;
SELECT CASE WHEN current_setting('tap.t5') = 'ok'
    THEN 'ok 5 - User A sees 2 messages, User C sees 0 messages'
    ELSE 'not ok 5 - User A sees 2 messages, User C sees 0 messages' END;

-------------------------------------------------------------------------------
-- TEST 6: app_notifications RLS -- recipient sees own notifications; 1-minute
-- tolerance on mark_read.
-------------------------------------------------------------------------------
DO $$
DECLARE
    v_a_count INT;
    v_c_count INT;
    v_mark_ok BOOLEAN := FALSE;
    v_stale_ok BOOLEAN := FALSE;
    v_n_id UUID;
BEGIN
    PERFORM set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
    SELECT COUNT(*) INTO v_a_count FROM public.app_notifications
    WHERE couple_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
      AND recipient_id = '11111111-1111-1111-1111-111111111111';

    PERFORM set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
    SELECT COUNT(*) INTO v_c_count FROM public.app_notifications;

    PERFORM set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
    SELECT id INTO v_n_id FROM public.app_notifications
    WHERE recipient_id = '11111111-1111-1111-1111-111111111111' AND read_at IS NULL
    LIMIT 1;
    IF v_n_id IS NOT NULL THEN
        UPDATE public.app_notifications SET read_at = now() WHERE id = v_n_id;
        IF FOUND THEN v_mark_ok := TRUE; END IF;
    END IF;

    SELECT id INTO v_n_id FROM public.app_notifications
    WHERE recipient_id = '11111111-1111-1111-1111-111111111111' AND read_at IS NULL
    LIMIT 1;
    IF v_n_id IS NOT NULL THEN
        BEGIN
            UPDATE public.app_notifications SET read_at = now() - INTERVAL '2 minutes' WHERE id = v_n_id;
        EXCEPTION WHEN OTHERS THEN
            v_stale_ok := TRUE;
        END;
    ELSE
        v_stale_ok := TRUE;
    END IF;

    PERFORM set_config('tap.t6', CASE WHEN v_a_count = 2 AND v_c_count = 0 AND v_mark_ok AND v_stale_ok THEN 'ok' ELSE 'not ok' END, true);
END $$;
SELECT CASE WHEN current_setting('tap.t6') = 'ok'
    THEN 'ok 6 - User A sees 2 notifications, User C sees 0 notifications; mark_read within 1 min works; stale mark_read rejected'
    ELSE 'not ok 6 - User A sees 2 notifications, User C sees 0 notifications; mark_read within 1 min works; stale mark_read rejected' END;

-------------------------------------------------------------------------------
-- TEST 7: Storage RLS -- avatar select self or partner.
-------------------------------------------------------------------------------
DO $$
DECLARE v_a INT; v_c INT;
BEGIN
    PERFORM set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
    SELECT COUNT(*) INTO v_a FROM storage.objects WHERE bucket_id = 'avatars';

    PERFORM set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
    SELECT COUNT(*) INTO v_c FROM storage.objects WHERE bucket_id = 'avatars';

    PERFORM set_config('tap.t7', CASE WHEN v_a = 2 AND v_c = 1 THEN 'ok' ELSE 'not ok' END, true);
END $$;
SELECT CASE WHEN current_setting('tap.t7') = 'ok'
    THEN 'ok 7 - User A sees 2 avatars, User C sees 1 avatar'
    ELSE 'not ok 7 - User A sees 2 avatars, User C sees 1 avatar' END;

-- Always rollback so test data is never saved
ROLLBACK;
