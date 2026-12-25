-- The daily question: the partner's answer stays closed until both have written.

DO $$
DECLARE
    v_today DATE := public.together_today();
    v_pair UUID;
    v_view JSONB;
    v_first TEXT;
    v_seen TEXT[];
    v_name TEXT;
BEGIN
    FOREACH v_name IN ARRAY ARRAY['savol_a', 'savol_b', 'savol_c', 'savol_d', 'savol_yolgiz'] LOOP
        PERFORM tests.add_user(v_name);
    END LOOP;
    v_pair := tests.make_pair('savol_a', 'savol_b');
    PERFORM tests.make_pair('savol_c', 'savol_d');

    PERFORM tests.as_user('savol_yolgiz');
    PERFORM tests.fails_with('SELECT public.get_daily_question()', 'active couple',
        'a person without a partner gets no daily question');

    PERFORM tests.as_user('savol_a');
    PERFORM tests.ok('daily_question' = ANY (public.get_server_features()),
        'the server says that it has the daily question');
    v_view := public.get_daily_question();
    v_first := v_view->>'uz';
    PERFORM tests.ok(length(v_first) > 5 AND length(v_view->>'en') > 5 AND (v_view->>'day')::DATE = v_today,
        'today has a question in both languages');
    PERFORM tests.ok(public.get_daily_question()->>'uz' = v_first, 'asking again brings the same question');
    PERFORM tests.fails_with(format('SELECT public.answer_daily_question(%L, %L)', v_today, '   '),
        '1 to 2000', 'an empty answer is refused');
    PERFORM tests.fails_with(format('SELECT public.answer_daily_question(%L, %L)', v_today, repeat('x', 2001)),
        '1 to 2000', 'a very long answer is refused');
    PERFORM tests.fails_with(format('SELECT public.answer_daily_question(%L, %L)', v_today + 1, 'x'),
        'no question', 'a day without a question cannot be answered');
    v_view := public.answer_daily_question(v_today, '  Birinchi javob ');
    PERFORM tests.ok(v_view->>'my_answer' = 'Birinchi javob' AND NOT (v_view->>'partner_answered')::BOOLEAN,
        'the own answer is stored');
    v_view := public.answer_daily_question(v_today, 'Tuzatilgan javob');
    PERFORM tests.ok(v_view->>'my_answer' = 'Tuzatilgan javob', 'it can be changed while the partner has not answered');

    PERFORM tests.as_user('savol_b');
    v_view := public.get_daily_question();
    PERFORM tests.ok(v_view->>'uz' = v_first, 'the partner has the same question');
    PERFORM tests.ok((v_view->>'partner_answered')::BOOLEAN AND v_view->>'partner_answer' IS NULL
        AND POSITION('Tuzatilgan' IN v_view::TEXT) = 0,
        'the partner learns that there is an answer, but not what it says');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications WHERE kind = 'question') = 1,
        'the partner is told once, not again after a change');
    PERFORM tests.refused('SELECT * FROM public.daily_answers', 'the answers cannot be read around the function');
    PERFORM tests.refused(
        format('INSERT INTO public.daily_answers (couple_id, day, user_id, answer) VALUES (%L, %L, %L, ''x'')',
               v_pair, v_today, tests.uid('savol_a')),
        'an answer cannot be written in the partner''s name');
    PERFORM tests.refused(format('SELECT public.daily_question_view(%L, %L)', v_pair, v_today),
        'the inner function cannot be called from the app');
    v_view := public.answer_daily_question(v_today, 'Ikkinchi javob');
    PERFORM tests.ok(v_view->>'partner_answer' = 'Tuzatilgan javob', 'after both have written, both answers are open');
    PERFORM tests.fails_with(format('SELECT public.answer_daily_question(%L, %L)', v_today, 'Boshqa'),
        'already open', 'an open answer cannot be changed any more');

    PERFORM tests.as_user('savol_a');
    PERFORM tests.ok(public.get_daily_question()->>'partner_answer' = 'Ikkinchi javob',
        'the first person sees the second answer too');
    PERFORM tests.fails_with(format('SELECT public.answer_daily_question(%L, %L)', v_today, 'Boshqa'),
        'already open', 'and cannot change the own one either');

    PERFORM tests.as_user('savol_c');
    v_view := public.get_daily_question();
    PERFORM tests.ok(NOT (v_view->>'partner_answered')::BOOLEAN AND v_view->>'my_answer' IS NULL,
        'another pair starts with an empty day');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.list_daily_questions()) = 0,
        'another pair''s history is empty');

    -- Earlier days, set up by the database owner.
    PERFORM tests.as_admin();
    INSERT INTO public.couple_questions (couple_id, day, question_id)
    SELECT v_pair, v_today - n, n + 1 FROM generate_series(1, 99) AS n;
    INSERT INTO public.daily_answers (couple_id, day, user_id, answer) VALUES
        (v_pair, v_today - 1, tests.uid('savol_b'), 'Kechagi sir'),
        (v_pair, v_today - 2, tests.uid('savol_a'), 'Eski a'),
        (v_pair, v_today - 2, tests.uid('savol_b'), 'Eski b');

    PERFORM tests.as_user('savol_a');
    PERFORM tests.ok(
        (SELECT array_agg(day->>'day') FROM public.list_daily_questions() AS day)
            = ARRAY[(v_today - 1)::TEXT, (v_today - 2)::TEXT],
        'the history holds the answered days, newest first');
    PERFORM tests.ok(
        (SELECT string_agg(day::TEXT, '') FROM public.list_daily_questions() AS day) NOT LIKE '%Kechagi sir%',
        'yesterday''s answer is closed too while the own one is missing');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.list_daily_questions(v_today - 1, 1)) = 1
        AND (SELECT day->>'partner_answer' FROM public.list_daily_questions(v_today - 1, 1) AS day) = 'Eski b',
        'the history comes in pages');
    PERFORM tests.ok(
        public.answer_daily_question(v_today - 1, 'Kech javob')->>'partner_answer' = 'Kechagi sir',
        'a late answer still opens the day');

    -- All hundred questions have been asked: the one from longest ago comes back.
    PERFORM tests.as_admin();
    DELETE FROM public.couple_questions WHERE couple_id = v_pair AND day = v_today;
    INSERT INTO public.couple_questions (couple_id, day, question_id) VALUES (v_pair, v_today - 150, 1);
    PERFORM tests.as_user('savol_a');
    PERFORM public.get_daily_question();
    PERFORM tests.as_admin();
    PERFORM tests.ok(
        (SELECT question_id FROM public.couple_questions WHERE couple_id = v_pair AND day = v_today) = 1,
        'when every question was asked, the oldest one comes back');
    PERFORM tests.ok(
        (SELECT COUNT(DISTINCT uz) = 100 AND COUNT(DISTINCT en) = 100 FROM public.daily_questions),
        'there are a hundred different questions');

    DELETE FROM public.couples WHERE id = v_pair;
    PERFORM tests.ok(NOT EXISTS (SELECT 1 FROM public.daily_answers WHERE couple_id = v_pair),
        'the answers go away together with the pair');
END;
$$;
