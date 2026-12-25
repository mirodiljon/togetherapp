-- Important dates: both people share one list, and nobody else sees it.

DO $$
DECLARE
    v_pair UUID;
    v_other UUID;
    v_name TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['sana_a', 'sana_b', 'sana_c', 'sana_d', 'sana_yolgiz'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    v_pair := tests.make_pair('sana_a', 'sana_b');
    v_other := tests.make_pair('sana_c', 'sana_d');

    PERFORM tests.as_user('sana_a');
    PERFORM tests.ok('important_dates' = ANY (public.get_server_features()), 'the server says that it has dates');
    PERFORM tests.changes(format(
        'INSERT INTO public.important_dates (couple_id, author_id, title, kind, event_date) VALUES (%L, %L, ''Tug''''ilgan kun'', ''birthday'', ''2000-02-29'')',
        v_pair, tests.uid('sana_a')), 1, 'a person can add a date');
    PERFORM tests.refused(format(
        'INSERT INTO public.important_dates (couple_id, author_id, title, event_date) VALUES (%L, %L, ''x'', ''2026-01-01'')',
        v_pair, tests.uid('sana_b')), 'a date cannot be added in the partner''s name');
    PERFORM tests.refused(format(
        'INSERT INTO public.important_dates (couple_id, author_id, title, event_date) VALUES (%L, %L, ''x'', ''2026-01-01'')',
        v_other, tests.uid('sana_a')), 'a date cannot be added to another pair');
    PERFORM tests.fails_with(format(
        'INSERT INTO public.important_dates (couple_id, author_id, title, event_date) VALUES (%L, %L, ''  '', ''2026-01-01'')',
        v_pair, tests.uid('sana_a')), 'violates check constraint', 'a date needs a name');
    PERFORM tests.fails_with(format(
        'INSERT INTO public.important_dates (couple_id, author_id, title, kind, event_date) VALUES (%L, %L, ''x'', ''boshqa'', ''2026-01-01'')',
        v_pair, tests.uid('sana_a')), 'violates check constraint', 'an unknown kind of date is refused');

    PERFORM tests.as_user('sana_b');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.important_dates) = 1, 'the partner sees it');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications WHERE kind = 'date') = 1, 'and is told about it');
    PERFORM tests.changes('UPDATE public.important_dates SET title = ''Mening kunim''', 1, 'the partner can correct it');
    PERFORM tests.refused(format('UPDATE public.important_dates SET couple_id = %L', v_other),
        'a date cannot be moved to another pair');
    PERFORM tests.refused(format('UPDATE public.important_dates SET author_id = %L', tests.uid('sana_b')),
        'the author of a date cannot be changed');

    PERFORM tests.as_user('sana_c');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.important_dates) = 0, 'another pair does not see it');
    PERFORM tests.changes('UPDATE public.important_dates SET title = ''x''', 0, 'another pair cannot change it');
    PERFORM tests.changes('DELETE FROM public.important_dates', 0, 'another pair cannot delete it');
    PERFORM tests.as_user('sana_yolgiz');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.important_dates) = 0, 'a person without a partner sees no dates');
    PERFORM tests.as_visitor();
    PERFORM tests.refused('SELECT * FROM public.important_dates', 'a visitor sees no dates');

    PERFORM tests.as_user('sana_b');
    PERFORM tests.changes('DELETE FROM public.important_dates', 1, 'either of the two can delete a date');
    PERFORM tests.as_admin();
END;
$$;
