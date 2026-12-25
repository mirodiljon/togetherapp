-- The wish list: both people share it, and nobody else sees it.

DO $$
DECLARE
    v_pair UUID;
    v_other UUID;
    v_name TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['orzu_a', 'orzu_b', 'orzu_c', 'orzu_d', 'orzu_yolgiz'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    v_pair := tests.make_pair('orzu_a', 'orzu_b');
    v_other := tests.make_pair('orzu_c', 'orzu_d');

    PERFORM tests.as_user('orzu_a');
    PERFORM tests.ok('wish_list' = ANY (public.get_server_features()), 'the server says that it has a wish list');
    PERFORM tests.changes(format(
        'INSERT INTO public.wishes (couple_id, author_id, title) VALUES (%L, %L, ''Samarqandga borish'')',
        v_pair, tests.uid('orzu_a')), 1, 'a person can add a wish');
    PERFORM tests.refused(format(
        'INSERT INTO public.wishes (couple_id, author_id, title) VALUES (%L, %L, ''x'')',
        v_pair, tests.uid('orzu_b')), 'a wish cannot be added in the partner''s name');
    PERFORM tests.refused(format(
        'INSERT INTO public.wishes (couple_id, author_id, title) VALUES (%L, %L, ''x'')',
        v_other, tests.uid('orzu_a')), 'a wish cannot be added to another pair');
    PERFORM tests.fails_with(format(
        'INSERT INTO public.wishes (couple_id, author_id, title) VALUES (%L, %L, ''  '')',
        v_pair, tests.uid('orzu_a')), 'violates check constraint', 'a wish needs words');
    PERFORM tests.refused('UPDATE public.wishes SET done_at = now()', 'the moment it came true is the server''s to say');

    PERFORM tests.as_user('orzu_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.wishes) = 1, 'the partner sees it');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications WHERE kind = 'wish') = 1, 'and is told about it');
    PERFORM tests.changes('UPDATE public.wishes SET is_done = true', 1, 'the partner can tick it');
    PERFORM tests.ok((SELECT done_at IS NOT NULL FROM public.wishes), 'and the server notes when');
    PERFORM tests.changes('UPDATE public.wishes SET is_done = false', 1, 'the tick can be taken back');
    PERFORM tests.ok((SELECT done_at IS NULL FROM public.wishes), 'and the moment goes with it');
    PERFORM tests.changes('UPDATE public.wishes SET is_done = true, title = ''Buxoroga borish''', 1, 'and set again');
    PERFORM tests.refused(format('UPDATE public.wishes SET couple_id = %L', v_other),
        'a wish cannot be moved to another pair');

    PERFORM tests.as_user('orzu_a');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications WHERE kind = 'wish') = 1,
        'ticking it twice tells the author once');

    PERFORM tests.as_user('orzu_c');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.wishes) = 0, 'another pair does not see it');
    PERFORM tests.changes('UPDATE public.wishes SET is_done = false', 0, 'another pair cannot change it');
    PERFORM tests.changes('DELETE FROM public.wishes', 0, 'another pair cannot delete it');
    PERFORM tests.as_user('orzu_yolgiz');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.wishes) = 0, 'a person without a partner sees no wishes');
    PERFORM tests.as_visitor();
    PERFORM tests.refused('SELECT * FROM public.wishes', 'a visitor sees no wishes');

    PERFORM tests.as_user('orzu_b');
    PERFORM tests.changes('DELETE FROM public.wishes', 1, 'either of the two can delete a wish');
    PERFORM tests.as_admin();
END;
$$;
