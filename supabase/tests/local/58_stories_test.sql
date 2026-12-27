-- Stories: only my own, only for my partner, seen once, mine to remove, and
-- gone on their own after a day.

DO $$
DECLARE
    v_pair UUID;
    v_path TEXT;
    v_story UUID;
BEGIN
    PERFORM tests.add_user('st_a');
    PERFORM tests.add_user('st_b');
    PERFORM tests.add_user('st_c');
    PERFORM tests.add_user('st_d');
    PERFORM tests.add_user('st_e');
    v_pair := tests.make_pair('st_a', 'st_b');
    PERFORM tests.make_pair('st_c', 'st_d');
    v_path := v_pair || '/' || tests.uid('st_a') || '_1700000000.jpg';

    PERFORM tests.as_user('st_a');
    PERFORM tests.ok('stories' = ANY (public.get_server_features()), 'the app is told the server can do stories');

    -- A visitor, and someone with no partner, cannot post.
    PERFORM tests.as_visitor();
    PERFORM tests.refused(
        format('INSERT INTO public.stories(couple_id, user_id, image_url, caption) VALUES (%L, %L, %L, %L)',
               v_pair, tests.uid('st_a'), v_path, 'hi'),
        'a visitor cannot post a story');
    PERFORM tests.as_user('st_e');
    PERFORM tests.refused(
        format('INSERT INTO public.stories(couple_id, user_id, caption) VALUES (%L, %L, %L)',
               v_pair, tests.uid('st_e'), 'hi'),
        'nor can somebody without a partner');

    -- I post one with a photo and a few words.
    PERFORM tests.as_user('st_a');
    INSERT INTO public.stories(couple_id, user_id, image_url, caption)
        VALUES (v_pair, tests.uid('st_a'), v_path, 'Bugun ajoyib kun')
        RETURNING id INTO v_story;
    PERFORM tests.ok((SELECT expires_at = created_at + INTERVAL '24 hours' FROM public.stories WHERE id = v_story),
        'it runs out after a day');
    PERFORM tests.ok((SELECT seen_at IS NULL FROM public.stories WHERE id = v_story),
        'and starts unseen');

    -- Words with no photo are fine; nothing at all is not.
    INSERT INTO public.stories(couple_id, user_id, caption)
        VALUES (v_pair, tests.uid('st_a'), 'salom');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.stories WHERE caption = 'salom') = 1,
        'a story may be words alone');
    BEGIN
        INSERT INTO public.stories(couple_id, user_id) VALUES (v_pair, tests.uid('st_a'));
        RAISE EXCEPTION 'NOT OK - an empty story was accepted';
    EXCEPTION WHEN check_violation THEN
        PERFORM tests.ok(true, 'a story with neither photo nor words is refused');
    END;

    -- I cannot post as my partner, nor put someone else's path in my photo.
    PERFORM tests.refused(
        format('INSERT INTO public.stories(couple_id, user_id, caption) VALUES (%L, %L, %L)',
               v_pair, tests.uid('st_b'), 'faked'),
        'I cannot post a story as my partner');
    PERFORM tests.refused(
        format('INSERT INTO public.stories(couple_id, user_id, image_url) VALUES (%L, %L, %L)',
               v_pair, tests.uid('st_a'), v_pair || '/' || tests.uid('st_b') || '_1.jpg'),
        'nor claim my partner''s photo path as mine');

    -- My partner sees it; the other pair sees nothing.
    PERFORM tests.as_user('st_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.stories) = 2, 'my partner sees my stories');
    PERFORM tests.as_user('st_c');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.stories) = 0, 'another pair sees nothing');

    -- My partner opening it marks it seen, once. I can never mark my own.
    PERFORM tests.as_user('st_a');
    PERFORM public.mark_story_seen(v_story);
    PERFORM tests.ok((SELECT seen_at IS NULL FROM public.stories WHERE id = v_story),
        'the one who posted cannot mark it seen');
    PERFORM tests.as_user('st_b');
    PERFORM public.mark_story_seen(v_story);
    PERFORM tests.as_user('st_a');
    PERFORM tests.ok((SELECT seen_at IS NOT NULL FROM public.stories WHERE id = v_story),
        'my partner opening it marks it seen');

    -- Nobody can write seen_at by hand.
    PERFORM tests.as_user('st_b');
    PERFORM tests.refused(
        format('UPDATE public.stories SET seen_at = now() WHERE id = %L', v_story),
        'seen cannot be set by hand');

    -- Only I remove my own story.
    PERFORM tests.as_user('st_b');
    DELETE FROM public.stories WHERE id = v_story;
    PERFORM tests.as_user('st_a');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.stories WHERE id = v_story) = 1,
        'my partner cannot delete my story');
    DELETE FROM public.stories WHERE id = v_story;
    PERFORM tests.ok((SELECT COUNT(*) FROM public.stories WHERE id = v_story) = 0,
        'I can delete my own');

    -- A story that has run out is hidden, and housekeeping frees it.
    PERFORM tests.as_admin();
    UPDATE public.stories SET expires_at = now() - INTERVAL '1 hour' WHERE couple_id = v_pair;
    PERFORM tests.as_user('st_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.stories) = 0, 'a story past its day is hidden');
    PERFORM tests.ok(public.delete_expired_stories() >= 1, 'housekeeping frees the old rows');

    RAISE NOTICE 'ok - stories';
END $$;
