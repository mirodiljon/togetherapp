-- After the end of a pair: each person leaves on their own, and is free again.

DO $$
DECLARE
    v_couple UUID;
    v_other UUID;
    v_next UUID;
    v_name TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['end_a', 'end_b', 'end_c', 'end_d', 'end_e'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    v_couple := tests.make_pair('end_a', 'end_b');
    v_other := tests.make_pair('end_c', 'end_d');
    INSERT INTO storage.objects (bucket_id, name) VALUES
        ('memories', v_couple || '/' || tests.uid('end_a') || '_1.jpg'),
        ('chat-attachments', v_couple || '/' || tests.uid('end_a') || '_2.m4a'),
        ('memories', v_couple || '/' || tests.uid('end_b') || '_3.jpg'),
        ('memories', v_other || '/' || tests.uid('end_c') || '_4.jpg'),
        ('avatars', tests.uid('end_a') || '/avatar_5.jpg');

    -- While the pair is active ------------------------------------------------
    PERFORM tests.as_user('end_a');
    INSERT INTO public.messages (couple_id, sender_id, content) VALUES (v_couple, tests.uid('end_a'), 'Salom');
    PERFORM public.start_my_location_sharing();
    PERFORM public.update_my_presence();
    PERFORM tests.ok(
        public.get_my_ended_pair() IS NULL AND NOT public.leave_ended_pair(),
        'an active pair cannot be left this way'
    );
    PERFORM public.request_pair_disconnect();
    PERFORM tests.ok(
        public.get_my_ended_pair() IS NULL AND NOT public.leave_ended_pair(),
        'nor while only one person wants to end it'
    );
    PERFORM tests.as_user('end_b');
    PERFORM public.request_pair_disconnect();

    -- What the first person sees ----------------------------------------------
    PERFORM tests.as_user('end_a');
    PERFORM tests.ok(
        (public.get_my_ended_pair() ->> 'partner_left') = 'false'
        AND jsonb_array_length(public.get_my_ended_pair() -> 'my_files') = 2,
        'after the end each person is told about the files they sent themselves'
    );
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM storage.objects WHERE bucket_id <> 'avatars') = 2
        AND (SELECT COUNT(*) FROM public.messages) = 0,
        'the partner''s files and the chat stay closed'
    );
    PERFORM tests.fails_with(
        'SELECT * FROM public.create_pair_invite()', 'already paired',
        'a new pair has to wait until the old one is left'
    );
    PERFORM tests.fails_with(
        'SELECT public.leave_ended_pair()', 'still stored', 'no file is left behind without a pair'
    );
    PERFORM tests.changes(
        format('DELETE FROM storage.objects WHERE name = %L', v_couple || '/' || tests.uid('end_b') || '_3.jpg'),
        0, 'the partner''s files cannot be deleted'
    );
    PERFORM tests.changes(
        format('DELETE FROM storage.objects WHERE name = %L', v_other || '/' || tests.uid('end_c') || '_4.jpg'),
        0, 'nor another pair''s files'
    );
    PERFORM tests.refused(
        format('INSERT INTO storage.objects (bucket_id, name) VALUES (''memories'', %L)',
               v_couple || '/' || tests.uid('end_a') || '_9.jpg'),
        'nothing new can be sent into an ended pair'
    );
    PERFORM tests.changes(
        'DELETE FROM storage.objects WHERE bucket_id <> ''avatars''', 2, 'the own files can be deleted'
    );
    PERFORM tests.ok(public.leave_ended_pair(), 'then the person can leave');
    PERFORM tests.ok(NOT public.leave_ended_pair(), 'and asking again does nothing');
    PERFORM tests.ok(public.get_my_ended_pair() IS NULL, 'the old pair is gone for them');

    -- The one who is still there ----------------------------------------------
    PERFORM tests.as_admin();
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.messages WHERE couple_id = v_couple) = 1
        AND (SELECT COUNT(*) FROM public.couple_members WHERE couple_id = v_couple) = 1
        AND NOT EXISTS (SELECT 1 FROM public.shared_locations WHERE user_id = tests.uid('end_a')),
        'one person alone cannot delete what both wrote, and leaves no location behind'
    );
    v_next := tests.make_pair('end_a', 'end_e');
    PERFORM tests.as_user('end_a');
    PERFORM tests.ok(
        (public.get_my_pairing_info() ->> 'couple_id')::UUID = v_next
        AND (SELECT COUNT(*) FROM public.messages) = 0,
        'the person who left can pair again, and starts empty'
    );
    PERFORM public.start_my_location_sharing();
    PERFORM public.update_my_presence();
    PERFORM tests.as_user('end_b');
    PERFORM tests.ok(
        (public.get_my_ended_pair() ->> 'partner_left') = 'true'
        AND (public.get_my_pairing_info() ->> 'is_paired') = 'false'
        AND (SELECT COUNT(*) FROM public.profiles WHERE id = tests.uid('end_a')) = 0,
        'the other one is told that nobody else is left, and sees nothing of the new pair'
    );
    DELETE FROM storage.objects WHERE bucket_id = 'memories';
    PERFORM tests.ok(public.leave_ended_pair(), 'the second person leaves the same way');
    PERFORM tests.as_admin();
    PERFORM tests.ok(
        NOT EXISTS (SELECT 1 FROM public.couples WHERE id = v_couple)
        AND NOT EXISTS (SELECT 1 FROM public.messages WHERE couple_id = v_couple)
        AND NOT EXISTS (SELECT 1 FROM storage.objects WHERE starts_with(name, v_couple::TEXT)),
        'then everything of the old pair is gone'
    );
    PERFORM tests.ok(
        EXISTS (SELECT 1 FROM public.couples WHERE id = v_next AND status = 'active')
        AND EXISTS (SELECT 1 FROM public.shared_locations WHERE couple_id = v_next)
        AND (SELECT COUNT(*) FROM storage.objects WHERE starts_with(name, v_other::TEXT)) = 1
        AND EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'avatars' AND starts_with(name, tests.uid('end_a')::TEXT)),
        'and other pairs, and the profile photo, are untouched'
    );

    -- Who may call it -----------------------------------------------------------
    PERFORM tests.as_visitor();
    PERFORM tests.refused('SELECT public.leave_ended_pair()', 'a visitor cannot call it');
    PERFORM tests.refused('SELECT public.get_my_ended_pair()', 'nor ask about it');
    PERFORM tests.as_user('end_c');
    PERFORM tests.refused(
        'SELECT * FROM public.my_ended_pair_files()', 'the inner list of files is not open to the app'
    );
    PERFORM tests.as_admin();
END;
$$;
