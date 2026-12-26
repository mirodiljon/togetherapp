-- Two pairs: Ali + Nilufar and Bek + Dilnoza. Karim has no partner.
-- Nobody may see or change anything that belongs to another pair.

DO $$
DECLARE
    v_ali_pair UUID;
    v_bek_pair UUID;
    v_message UUID;
    v_reply UUID;
    v_entry UUID;
    v_memory UUID;
    v_note UUID;
    v_table TEXT;
    v_name TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['ali', 'nilufar', 'bek', 'dilnoza', 'karim'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    v_ali_pair := tests.make_pair('ali', 'nilufar');
    v_bek_pair := tests.make_pair('bek', 'dilnoza');

    -- Every table is protected, and a visitor who is not signed in gets nothing.
    FOR v_table IN
        SELECT c.relname FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relkind = 'r'
    LOOP
        PERFORM tests.ok(
            (SELECT relrowsecurity FROM pg_class
             WHERE oid = format('public.%I', v_table)::regclass),
            'row level security is on for ' || v_table
        );
        PERFORM tests.as_visitor();
        PERFORM tests.refused(
            format('SELECT 1 FROM public.%I', v_table),
            'a visitor cannot read ' || v_table
        );
        PERFORM tests.as_admin();
    END LOOP;

    PERFORM tests.ok(
        NOT EXISTS (
            SELECT 1 FROM pg_proc p
            JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public'
              AND has_function_privilege('anon', p.oid, 'EXECUTE')
              -- They need the phone's own key. The first tells only counts, the
              -- others move or end this person's own sharing.
              AND p.proname <> ALL (ARRAY[
                  'check_notifications', 'share_location_with_key', 'stop_location_sharing_with_key'
              ])
        ),
        'a visitor cannot call any function but the three for closed phones'
    );
    PERFORM tests.ok(
        NOT EXISTS (
            SELECT 1 FROM pg_proc p
            JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public'
              AND p.prosecdef
              AND NOT COALESCE(p.proconfig::TEXT LIKE '%search_path=%', FALSE)
        ),
        'every privileged function has a fixed search path'
    );

    PERFORM tests.ok(
        NOT EXISTS (
            SELECT 1 FROM pg_proc p
            JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public'
              AND p.proname IN ('set_updated_at', 'handle_new_user', 'enforce_two_active_couple_members',
                                'enqueue_partner_notification', 'notify_partner_of_message',
                                'notify_partner_of_diary_entry', 'can_finalize_pair_disconnect',
                                'finalize_pair_disconnect', 'rls_auto_enable')
              AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
        ),
        'a signed-in user cannot call the internal functions'
    );

    -- Profiles ----------------------------------------------------------------
    PERFORM tests.as_user('ali');
    PERFORM tests.ok(
        (SELECT array_agg(display_name ORDER BY display_name) FROM public.profiles)
            = ARRAY['ali', 'nilufar'],
        'a user sees only the own and the partner''s profile'
    );
    PERFORM tests.changes(
        format('UPDATE public.profiles SET bio = ''x'' WHERE id = %L', tests.uid('nilufar')),
        0, 'a user cannot edit the partner''s profile'
    );
    PERFORM tests.changes(
        format('UPDATE public.profiles SET bio = ''salom'' WHERE id = %L', tests.uid('ali')),
        1, 'a user can edit the own profile'
    );

    PERFORM tests.changes(
        format('UPDATE public.profiles SET id = id WHERE id = %L', tests.uid('nilufar')),
        0, 'a user cannot touch the partner''s profile row at all'
    );

    -- Pair membership ---------------------------------------------------------
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.couple_members) = 2,
        'a user sees only the two members of the own pair'
    );
    PERFORM tests.refused(
        format('DELETE FROM public.couple_members WHERE user_id = %L', tests.uid('ali')),
        'nobody can leave a pair alone, without the approval step'
    );
    PERFORM tests.as_user('karim');
    PERFORM tests.refused(
        format('INSERT INTO public.couple_members (couple_id, user_id) VALUES (%L, %L)',
               v_ali_pair, tests.uid('karim')),
        'nobody can add themselves to a pair'
    );
    PERFORM tests.refused(
        'INSERT INTO public.couples DEFAULT VALUES',
        'nobody can create a pair directly'
    );
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.couples) = 0
        AND (SELECT COUNT(*) FROM public.couple_members) = 0,
        'a user without a partner sees no pairs'
    );

    -- Messages ----------------------------------------------------------------
    PERFORM tests.as_user('ali');
    INSERT INTO public.messages (couple_id, sender_id, content)
    VALUES (v_ali_pair, tests.uid('ali'), 'Salom')
    RETURNING id INTO v_message;
    PERFORM tests.ok(
        (SELECT NOT is_read AND NOT is_important FROM public.messages WHERE id = v_message),
        'a new message is unread and unmarked'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.messages (couple_id, sender_id, content, is_read, read_at) VALUES (%L, %L, ''x'', TRUE, NOW())',
               v_ali_pair, tests.uid('ali')),
        'a message cannot be sent as already read'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.messages (couple_id, sender_id, content) VALUES (%L, %L, ''x'')',
               v_ali_pair, tests.uid('nilufar')),
        'a message cannot be sent in the partner''s name'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.messages (couple_id, sender_id, content) VALUES (%L, %L, ''x'')',
               v_bek_pair, tests.uid('ali')),
        'a message cannot be sent into another pair'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.messages (couple_id, sender_id, media_url, media_type) VALUES (%L, %L, %L, ''image'')',
               v_ali_pair, tests.uid('ali'), v_bek_pair || '/' || tests.uid('ali') || '_1.jpg'),
        'a message cannot point to another pair''s file'
    );
    PERFORM tests.refused(
        format('UPDATE public.messages SET content = ''x'' WHERE id = %L', v_message),
        'the text of a sent message cannot be changed'
    );

    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT content FROM public.messages) = 'Salom',
        'the partner receives the message'
    );
    PERFORM public.mark_messages_as_read(v_ali_pair);
    PERFORM tests.ok(
        (SELECT is_read AND read_at IS NOT NULL FROM public.messages WHERE id = v_message),
        'the partner can mark it as read'
    );
    PERFORM tests.ok(
        public.set_message_important(v_message, TRUE),
        'the partner can mark it as important'
    );
    PERFORM tests.ok(
        (SELECT is_important AND content = 'Salom' FROM public.messages WHERE id = v_message),
        'the mark is saved and leaves the text as it was'
    );
    PERFORM tests.changes(
        format('DELETE FROM public.messages WHERE id = %L', v_message),
        0, 'a user cannot delete the partner''s message'
    );
    INSERT INTO public.messages (couple_id, sender_id, content)
    VALUES (v_ali_pair, tests.uid('nilufar'), 'Va alaykum')
    RETURNING id INTO v_reply;

    PERFORM tests.as_user('ali');
    PERFORM public.set_message_important(v_message, FALSE);
    PERFORM tests.ok(
        (SELECT NOT is_important FROM public.messages WHERE id = v_message),
        'either person can take the mark off'
    );
    PERFORM tests.changes(
        format('DELETE FROM public.messages WHERE id = %L', v_message),
        1, 'the sender can delete the own message'
    );
    INSERT INTO public.messages (couple_id, sender_id, content)
    VALUES (v_ali_pair, tests.uid('ali'), 'Eski xabar')
    RETURNING id INTO v_message;
    PERFORM tests.as_admin();
    UPDATE public.messages SET created_at = now() - INTERVAL '6 minutes' WHERE id = v_message;
    PERFORM tests.as_user('ali');
    PERFORM tests.changes(
        format('DELETE FROM public.messages WHERE id = %L', v_message),
        0, 'a message older than five minutes stays'
    );
    PERFORM tests.as_admin();
    DELETE FROM public.app_notifications WHERE reference_id = v_message;
    DELETE FROM public.messages WHERE id = v_message;

    PERFORM tests.as_user('bek');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.messages) = 0,
        'another pair cannot read the messages'
    );
    PERFORM tests.ok(
        NOT public.set_message_important(v_reply, TRUE),
        'another pair cannot mark the messages'
    );
    PERFORM tests.refused(
        format('SELECT public.mark_messages_as_read(%L)', v_ali_pair),
        'another pair cannot mark the messages as read'
    );

    -- Diary -------------------------------------------------------------------
    PERFORM tests.as_user('ali');
    INSERT INTO public.shared_diary_entries (couple_id, author_id, body)
    VALUES (v_ali_pair, tests.uid('ali'), 'Birinchi yozuv')
    RETURNING id INTO v_entry;
    PERFORM tests.changes(
        format('UPDATE public.shared_diary_entries SET body = ''Tuzatildi'' WHERE id = %L', v_entry),
        1, 'the author can edit a diary entry'
    );
    PERFORM tests.refused(
        format('UPDATE public.shared_diary_entries SET couple_id = %L WHERE id = %L', v_bek_pair, v_entry),
        'a diary entry cannot be moved to another pair'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.shared_diary_entries (couple_id, author_id, body) VALUES (%L, %L, ''x'')',
               v_ali_pair, tests.uid('nilufar')),
        'a diary entry cannot be written in the partner''s name'
    );
    PERFORM tests.fails_with(
        format('INSERT INTO public.shared_diary_entries (couple_id, author_id, body) VALUES (%L, %L, ''   '')',
               v_ali_pair, tests.uid('ali')),
        'shared_diary_entries_body_check', 'an empty diary entry is not saved'
    );

    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT body FROM public.shared_diary_entries) = 'Tuzatildi',
        'the partner reads the diary entry'
    );
    PERFORM tests.changes(
        format('UPDATE public.shared_diary_entries SET body = ''x'' WHERE id = %L', v_entry),
        0, 'the partner cannot edit it'
    );
    PERFORM tests.changes(
        format('DELETE FROM public.shared_diary_entries WHERE id = %L', v_entry),
        0, 'the partner cannot delete it'
    );

    PERFORM tests.as_user('bek');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.shared_diary_entries) = 0,
        'another pair cannot read the diary'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.shared_diary_entries (couple_id, author_id, body) VALUES (%L, %L, ''x'')',
               v_ali_pair, tests.uid('bek')),
        'another pair cannot write into the diary'
    );

    -- Notices about new messages and diary entries ------------------------------
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.app_notifications) = 0,
        'another pair sees none of the notices'
    );
    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT array_agg(kind ORDER BY kind) FROM public.app_notifications)
            = ARRAY['diary', 'message'],
        'the partner gets one notice for the message and one for the diary entry'
    );
    SELECT id INTO v_note FROM public.app_notifications WHERE kind = 'diary';
    PERFORM tests.changes(
        format('UPDATE public.app_notifications SET read_at = NOW() WHERE id = %L', v_note),
        1, 'the partner can mark a notice as read'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.app_notifications (couple_id, recipient_id, actor_id, kind, reference_id) VALUES (%L, %L, %L, ''message'', %L)',
               v_ali_pair, tests.uid('ali'), tests.uid('nilufar'), v_note),
        'nobody can make up a notice'
    );
    PERFORM tests.as_user('ali');
    PERFORM tests.ok(
        NOT EXISTS (SELECT 1 FROM public.app_notifications WHERE recipient_id <> tests.uid('ali')),
        'a user does not see the partner''s notices'
    );

    -- Online status -----------------------------------------------------------
    PERFORM tests.as_user('ali');
    PERFORM public.update_my_presence();
    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT last_seen_at = NOW() FROM public.couple_presence
         WHERE user_id = tests.uid('ali')),
        'the partner sees when the app was last open, by the server''s clock'
    );
    PERFORM tests.refused(
        'UPDATE public.couple_presence SET last_seen_at = NOW()',
        'nobody can change an online status directly'
    );
    PERFORM tests.refused(
        format('INSERT INTO public.couple_presence (user_id, couple_id) VALUES (%L, %L)',
               tests.uid('nilufar'), v_ali_pair),
        'nobody can write an online status directly'
    );
    PERFORM tests.as_user('bek');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.couple_presence) = 0,
        'another pair cannot see the online status'
    );
    PERFORM tests.as_user('nilufar');
    PERFORM public.clear_my_presence();
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.couple_presence) = 1,
        'clearing the own status leaves the partner''s status alone'
    );
    PERFORM tests.as_user('ali');
    PERFORM public.clear_my_presence();
    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.couple_presence) = 0,
        'a cleared status is gone for the partner too'
    );
    PERFORM tests.as_user('karim');
    PERFORM tests.fails_with(
        'SELECT public.update_my_presence()', 'active paired session',
        'a user without a partner has no online status'
    );

    -- Location ----------------------------------------------------------------
    PERFORM tests.as_user('ali');
    PERFORM tests.refused(
        'SELECT public.update_my_location(41.3, 69.2)',
        'a location is not accepted before the person turns sharing on'
    );
    PERFORM public.start_my_location_sharing();
    PERFORM public.update_my_location(41.3, 69.2);
    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT latitude FROM public.shared_locations) = 41.3,
        'the partner sees a location that is shared'
    );
    PERFORM tests.refused(
        'UPDATE public.shared_locations SET latitude = 0',
        'nobody can change a location directly'
    );
    PERFORM tests.as_user('bek');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.shared_locations) = 0,
        'another pair cannot see the location'
    );
    PERFORM tests.as_admin();
    UPDATE public.shared_locations SET sharing_expires_at = NOW() - INTERVAL '1 second';
    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.shared_locations) = 0,
        'the location disappears when the hour is over'
    );
    PERFORM tests.as_user('ali');
    PERFORM public.stop_my_location_sharing();
    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.shared_locations) = 0,
        'the location is gone after sharing is turned off'
    );

    -- Memories ----------------------------------------------------------------
    PERFORM tests.as_user('ali');
    INSERT INTO public.memories (couple_id, user_id, image_url, caption)
    VALUES (v_ali_pair, tests.uid('ali'), v_ali_pair || '/' || tests.uid('ali') || '_1.jpg', 'Bog‘')
    RETURNING id INTO v_memory;
    PERFORM tests.refused(
        format('INSERT INTO public.memories (couple_id, user_id, image_url) VALUES (%L, %L, %L)',
               v_ali_pair, tests.uid('ali'), v_bek_pair || '/' || tests.uid('ali') || '_1.jpg'),
        'a memory cannot point to another pair''s photo'
    );
    PERFORM tests.as_user('nilufar');
    PERFORM tests.changes(
        format('UPDATE public.memories SET is_favorite = TRUE WHERE id = %L', v_memory),
        0, 'the partner cannot change the favourite mark on the owner''s memory'
    );
    PERFORM tests.changes(
        format('DELETE FROM public.memories WHERE id = %L', v_memory),
        0, 'the partner cannot delete the owner''s memory'
    );
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.memories WHERE id = v_memory) = 1,
        'the partner sees the memory'
    );
    PERFORM tests.as_user('ali');
    PERFORM tests.changes(
        format('UPDATE public.memories SET is_favorite = TRUE WHERE id = %L', v_memory),
        1, 'the owner can mark the own memory as a favourite'
    );
    PERFORM tests.refused(
        format('UPDATE public.memories SET couple_id = %L WHERE id = %L', v_bek_pair, v_memory),
        'a memory cannot be moved to another pair'
    );
    PERFORM tests.as_user('bek');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.memories) = 0,
        'another pair cannot see the memories'
    );

    -- Files -------------------------------------------------------------------
    PERFORM tests.as_user('ali');
    INSERT INTO storage.objects (bucket_id, name) VALUES
        ('chat-attachments', v_ali_pair || '/' || tests.uid('ali') || '_1.jpg'),
        ('memories', v_ali_pair || '/' || tests.uid('ali') || '_1.jpg'),
        ('avatars', tests.uid('ali') || '/avatar_1.jpg');
    PERFORM tests.refused(
        format('INSERT INTO storage.objects (bucket_id, name) VALUES (''chat-attachments'', %L)',
               v_bek_pair || '/' || tests.uid('ali') || '_1.jpg'),
        'a file cannot be put into another pair''s folder'
    );
    PERFORM tests.refused(
        format('INSERT INTO storage.objects (bucket_id, name) VALUES (''avatars'', %L)',
               tests.uid('nilufar') || '/avatar_1.jpg'),
        'a profile photo cannot be put into another person''s folder'
    );
    PERFORM tests.refused(
        format('INSERT INTO storage.objects (bucket_id, name) VALUES (''avatars'', %L)',
               tests.uid('ali') || '/ichki/avatar_1.jpg'),
        'a profile photo cannot be put into a deeper folder'
    );
    PERFORM tests.refused(
        format('INSERT INTO storage.objects (bucket_id, name) VALUES (''chat-attachments'', %L)',
               v_ali_pair || '/' || tests.uid('nilufar') || '_2.jpg'),
        'a chat file cannot be uploaded in the partner''s name'
    );
    PERFORM tests.as_user('nilufar');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM storage.objects) = 3,
        'the partner sees the shared files and the profile photo'
    );
    PERFORM tests.changes(
        'DELETE FROM storage.objects WHERE bucket_id = ''chat-attachments''',
        0, 'the partner cannot delete the sender''s chat file'
    );
    PERFORM tests.changes(
        'DELETE FROM storage.objects WHERE bucket_id = ''memories''',
        0, 'the partner cannot delete the photo of the owner''s memory'
    );
    PERFORM tests.as_user('bek');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM storage.objects) = 0,
        'another pair sees no files'
    );
    PERFORM tests.as_user('ali');
    PERFORM tests.changes(
        'DELETE FROM storage.objects WHERE bucket_id = ''chat-attachments''',
        1, 'the sender can delete the own chat file'
    );
    PERFORM tests.changes(
        'DELETE FROM storage.objects WHERE bucket_id = ''memories''',
        1, 'the owner can delete the photo of the own memory'
    );
    PERFORM tests.changes(
        'DELETE FROM public.memories',
        1, 'the owner can delete the own memory'
    );
    PERFORM tests.as_admin();
    PERFORM tests.ok(
        NOT EXISTS (SELECT 1 FROM storage.buckets WHERE public),
        'every file bucket is private'
    );
    PERFORM tests.ok(
        (SELECT array_agg(tablename::TEXT ORDER BY tablename)
         FROM pg_publication_tables WHERE pubname = 'supabase_realtime')
            = ARRAY['app_notifications', 'couple_presence', 'important_dates', 'memories',
                    'messages', 'shared_diary_entries', 'shared_locations', 'wishes'],
        'live updates are on for exactly these tables'
    );
END;
$$;
