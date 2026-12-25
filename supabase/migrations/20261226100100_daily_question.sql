-- "Kun savoli": every day the pair gets one question, the same one on both
-- phones. An answer opens for the partner only after the partner has answered
-- too. The database keeps that rule: nobody can read the three tables directly,
-- and the functions below never return the partner's words too early.
--
-- Only new tables and functions are added.

CREATE TABLE IF NOT EXISTS public.daily_questions (
    id integer PRIMARY KEY,
    uz text NOT NULL,
    en text NOT NULL,
    is_active boolean NOT NULL DEFAULT true
);

-- Which question a pair got on which day.
CREATE TABLE IF NOT EXISTS public.couple_questions (
    couple_id uuid NOT NULL REFERENCES public.couples (id) ON DELETE CASCADE,
    day date NOT NULL,
    question_id integer NOT NULL REFERENCES public.daily_questions (id),
    PRIMARY KEY (couple_id, day)
);

CREATE TABLE IF NOT EXISTS public.daily_answers (
    couple_id uuid NOT NULL,
    day date NOT NULL,
    user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
    answer text NOT NULL CHECK (length(btrim(answer)) > 0 AND length(answer) <= 2000),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (couple_id, day, user_id),
    FOREIGN KEY (couple_id, day) REFERENCES public.couple_questions (couple_id, day) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS daily_answers_user_idx ON public.daily_answers (user_id);

-- Row Level Security is on and there is no rule that opens anything, so the
-- functions are the only way in.
ALTER TABLE public.daily_questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couple_questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_answers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.daily_questions, public.couple_questions, public.daily_answers
    FROM PUBLIC, anon, authenticated;

-- One day for both people, wherever each of them is. It changes at midnight in
-- Tashkent.
CREATE OR REPLACE FUNCTION public.together_today() RETURNS date
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$ SELECT (now() AT TIME ZONE 'Asia/Tashkent')::date $function$;

-- internal: one day as the signed-in person may see it.
CREATE OR REPLACE FUNCTION public.daily_question_view(p_couple_id uuid, p_day date) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
    SELECT jsonb_build_object(
        'day', asked.day,
        'uz', question.uz,
        'en', question.en,
        'my_answer', mine.answer,
        'partner_answered', theirs.user_id IS NOT NULL,
        -- Closed until the reader has answered.
        'partner_answer', CASE WHEN mine.user_id IS NOT NULL THEN theirs.answer END
    )
    FROM public.couple_questions AS asked
    JOIN public.daily_questions AS question ON question.id = asked.question_id
    LEFT JOIN public.daily_answers AS mine
        ON mine.couple_id = asked.couple_id AND mine.day = asked.day AND mine.user_id = auth.uid()
    LEFT JOIN public.daily_answers AS theirs
        ON theirs.couple_id = asked.couple_id AND theirs.day = asked.day AND theirs.user_id <> auth.uid()
    WHERE asked.couple_id = p_couple_id AND asked.day = p_day;
$function$;

-- app: today's question. The first call of the day picks it.
CREATE OR REPLACE FUNCTION public.get_daily_question() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_couple uuid := public.get_my_couple_id();
    v_day date := public.together_today();
BEGIN
    IF v_couple IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    -- A question comes back only after all the others have been asked.
    INSERT INTO public.couple_questions (couple_id, day, question_id)
    SELECT v_couple, v_day, question.id
    FROM public.daily_questions AS question
    LEFT JOIN public.couple_questions AS asked
        ON asked.question_id = question.id AND asked.couple_id = v_couple
    WHERE question.is_active
      AND NOT EXISTS (SELECT 1 FROM public.couple_questions WHERE couple_id = v_couple AND day = v_day)
    GROUP BY question.id
    ORDER BY max(asked.day) NULLS FIRST, question.id
    LIMIT 1
    ON CONFLICT (couple_id, day) DO NOTHING;

    RETURN public.daily_question_view(v_couple, v_day);
END;
$function$;

-- app: stores or changes the own answer. It can be changed until both people
-- have answered; from then on both answers stay as they were written.
CREATE OR REPLACE FUNCTION public.answer_daily_question(p_day date, p_answer text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_me uuid := auth.uid();
    v_couple uuid := public.get_my_couple_id();
    v_answer text := btrim(COALESCE(p_answer, ''));
    v_mine boolean;
    v_theirs boolean;
BEGIN
    IF v_couple IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    IF v_answer = '' OR length(v_answer) > 2000 THEN
        RAISE EXCEPTION 'The answer must have 1 to 2000 characters.' USING ERRCODE = '22023';
    END IF;
    -- The lock lets the two people answer in the same second without one of
    -- them changing an answer that the other has just opened.
    PERFORM 1 FROM public.couple_questions WHERE couple_id = v_couple AND day = p_day FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'There is no question for this day.' USING ERRCODE = 'P0002';
    END IF;
    SELECT COALESCE(bool_or(user_id = v_me), false), COALESCE(bool_or(user_id <> v_me), false)
    INTO v_mine, v_theirs
    FROM public.daily_answers WHERE couple_id = v_couple AND day = p_day;
    IF v_mine AND v_theirs THEN
        RAISE EXCEPTION 'Both answers are already open.' USING ERRCODE = '55000';
    END IF;

    INSERT INTO public.daily_answers (couple_id, day, user_id, answer)
    VALUES (v_couple, p_day, v_me, v_answer)
    ON CONFLICT (couple_id, day, user_id) DO UPDATE SET answer = EXCLUDED.answer, updated_at = now();
    IF NOT v_mine THEN
        PERFORM public.enqueue_partner_notification(v_couple, v_me, 'question', gen_random_uuid());
    END IF;
    RETURN public.daily_question_view(v_couple, p_day);
END;
$function$;

-- app: earlier days that at least one of the two answered, newest first.
CREATE OR REPLACE FUNCTION public.list_daily_questions(p_before date DEFAULT NULL, p_limit integer DEFAULT 20)
RETURNS SETOF jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
    SELECT public.daily_question_view(asked.couple_id, asked.day)
    FROM public.couple_questions AS asked
    WHERE asked.couple_id = public.get_my_couple_id()
      AND asked.day < COALESCE(p_before, public.together_today())
      AND EXISTS (
          SELECT 1 FROM public.daily_answers AS given
          WHERE given.couple_id = asked.couple_id AND given.day = asked.day
      )
    ORDER BY asked.day DESC
    LIMIT least(greatest(COALESCE(p_limit, 20), 1), 50);
$function$;

REVOKE ALL ON FUNCTION
    public.together_today(), public.daily_question_view(uuid, date), public.get_daily_question(),
    public.answer_daily_question(date, text), public.list_daily_questions(date, integer)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
    public.get_daily_question(), public.answer_daily_question(date, text), public.list_daily_questions(date, integer)
TO authenticated;

-- The questions. New ones can be added later with the next free numbers.
INSERT INTO public.daily_questions (id, uz, en) VALUES
    (1, 'Bugun sizni nima xursand qildi?', 'What made you happy today?'),
    (2, 'Bir-birimizni birinchi marta ko‘rgan kunimizdan nimani eslaysiz?', 'What do you remember from the day we first met?'),
    (3, 'Mening qaysi odatim sizga yoqadi?', 'Which of my habits do you like?'),
    (4, 'Hozir istagan joyga ketsak, qayerga borardik?', 'If we could leave right now, where would we go?'),
    (5, 'Bolaligingizdagi eng yorqin xotira qaysi?', 'What is your brightest childhood memory?'),
    (6, 'Bugun kimga rahmat aytgingiz keldi va nega?', 'Who did you want to thank today, and why?'),
    (7, 'Birga pishirishni xohlagan taomingiz qaysi?', 'What dish would you like us to cook together?'),
    (8, 'Qaysi qo‘shiq sizga meni eslatadi?', 'Which song reminds you of me?'),
    (9, 'Charchaganingizda sizga nima yordam beradi?', 'What helps you when you are tired?'),
    (10, 'Besh yildan keyin bizni qanday tasavvur qilasiz?', 'How do you picture us in five years?'),
    (11, 'Men aytgan qaysi gap yodingizda qolgan?', 'Which words of mine have stayed with you?'),
    (12, 'Mukammal dam olish kuningiz qanday o‘tadi?', 'What does your perfect day off look like?'),
    (13, 'Yaqinda nimani yangi o‘rgandingiz?', 'What have you learned recently?'),
    (14, 'Qaysi filmni birga qayta ko‘rgingiz keladi?', 'Which film would you like to watch again together?'),
    (15, 'Bugun o‘zingiz bilan nima uchun faxrlandingiz?', 'What were you proud of yourself for today?'),
    (16, 'Bir kunga joy almashsak, birinchi nima qilardingiz?', 'If we swapped places for a day, what would you do first?'),
    (17, 'Sizga eng yoqqan sovg‘a qaysi bo‘lgan?', 'What is the best gift you have ever received?'),
    (18, 'Qaysi faslni yaxshi ko‘rasiz va nega?', 'Which season do you love, and why?'),
    (19, 'Men sizni qachon eng ko‘p kuldirganman?', 'When did I make you laugh the most?'),
    (20, 'Birga boshlashni xohlagan odatingiz bormi?', 'Is there a habit you would like us to start together?'),
    (21, 'Sizga uyni nima uy qiladi?', 'What makes a home feel like home to you?'),
    (22, 'Ota-onangizdan olgan eng foydali maslahat qaysi?', 'What is the best advice you got from your parents?'),
    (23, 'Bugun nimani boshqacha qilgan bo‘lardingiz?', 'What would you have done differently today?'),
    (24, 'Bizning qaysi suratimizni eng yaxshi ko‘rasiz?', 'Which photo of us do you love most?'),
    (25, 'Sizni nima tez tinchlantiradi?', 'What calms you down quickly?'),
    (26, 'Bir oy ishlamasangiz, vaqtni nimaga sarflardingiz?', 'If you had a month off work, how would you spend it?'),
    (27, 'Mendan qaysi savolni ko‘proq so‘rashimni xohlaysiz?', 'Which question do you wish I asked you more often?'),
    (28, 'Do‘stlaringizdan kimni eng ko‘p sog‘indingiz?', 'Which friend do you miss the most?'),
    (29, 'Bolaligingizda kim bo‘lishni orzu qilgansiz?', 'What did you dream of becoming as a child?'),
    (30, 'Bu hafta sizga nima kuch berdi?', 'What gave you strength this week?'),
    (31, 'Birga o‘tgan eng qiziq sayohatimiz qaysi?', 'What was our most interesting trip?'),
    (32, 'Mening qaysi taomim yoki choyim sizga yoqadi?', 'Which meal or tea of mine do you like?'),
    (33, 'Sizga qaysi iltifot eng ko‘p ta’sir qilgan?', 'Which compliment has touched you the most?'),
    (34, 'Nimani hech qachon tashlab yubormaysiz?', 'What would you never throw away?'),
    (35, 'Keyingi dam olish kuni nima qilamiz?', 'What shall we do on our next day off?'),
    (36, 'Qaysi kitob yoki hikoya sizni o‘zgartirgan?', 'Which book or story has changed you?'),
    (37, 'Qachon o‘zingizni eng xotirjam his qilasiz?', 'When do you feel most at peace?'),
    (38, 'Bizning munosabatimizda nimani asrab qolishni xohlaysiz?', 'What do you want to keep in our relationship?'),
    (39, 'Yomg‘irli kunni qanday o‘tkazishni yoqtirasiz?', 'How do you like to spend a rainy day?'),
    (40, 'Mendan nimani o‘rgandingiz?', 'What have you learned from me?'),
    (41, 'Hozir nimadan eng ko‘p xavotirdasiz?', 'What worries you the most right now?'),
    (42, 'Kimning uyida mehmon bo‘lish sizga yoqadi?', 'Whose home do you love to visit?'),
    (43, 'Siz uchun ideal nonushta qanday?', 'What is your ideal breakfast?'),
    (44, 'Qaysi kunimizni qayta yashagingiz keladi?', 'Which of our days would you like to live again?'),
    (45, 'Bugun sizni nima hayron qoldirdi?', 'What surprised you today?'),
    (46, 'Qo‘limizda cheksiz pul bo‘lsa, birinchi nima qilardik?', 'If we had endless money, what would we do first?'),
    (47, 'Meni bir so‘z bilan ta’riflasangiz, qaysi so‘z bo‘lardi?', 'If you had to describe me in one word, what would it be?'),
    (48, 'Qaysi hid sizga bolalikni eslatadi?', 'Which smell reminds you of childhood?'),
    (49, 'Bizga qaysi yangi an’ana yarashadi?', 'Which new tradition would suit us?'),
    (50, 'Siz qachon menga suyanganingizni his qilgansiz?', 'When did you feel you could lean on me?'),
    (51, 'Qaysi tilni bilishni xohlardingiz?', 'Which language do you wish you could speak?'),
    (52, 'Oxirgi marta qachon qattiq kulgansiz?', 'When did you last laugh really hard?'),
    (53, 'O‘zingizdagi qaysi fazilatni yaxshi ko‘rasiz?', 'Which quality do you love in yourself?'),
    (54, 'Menga aytishga uyalgan yoqimli gapingiz bormi?', 'Is there something nice you were too shy to tell me?'),
    (55, 'Birga qaysi sport yoki o‘yin bilan shug‘ullanardik?', 'Which sport or game should we take up together?'),
    (56, 'Bugungi kunga necha baho berasiz va nega?', 'What score would you give today, and why?'),
    (57, 'Qaysi odam sizga namuna bo‘lgan?', 'Who has been a role model for you?'),
    (58, 'Kechqurun birga nima qilishni yoqtirasiz?', 'What do you like us to do in the evening?'),
    (59, 'Qaysi qo‘rquvingizni yengib o‘tgansiz?', 'Which fear have you overcome?'),
    (60, 'Meni nima xursand qiladi, deb o‘ylaysiz?', 'What do you think makes me happy?'),
    (61, 'Uyimizda qaysi burchak eng qulay bo‘lsin?', 'Which corner of our home should be the cosiest?'),
    (62, 'Kelasi yil nimaga erishishni xohlaysiz?', 'What do you want to achieve next year?'),
    (63, 'Qaysi mayda ish sizga mehr bo‘lib tuyuladi?', 'Which small thing feels like love to you?'),
    (64, 'Telefonsiz bir kun qanday o‘tardi?', 'What would a day without phones look like?'),
    (65, 'Qaysi milliy taomimizni eng ko‘p sog‘inasiz?', 'Which national dish do you miss the most?'),
    (66, 'Qaysi qarorim sizga yoqqan?', 'Which decision of mine did you like?'),
    (67, 'Siz uchun ishonch nimadan boshlanadi?', 'Where does trust begin for you?'),
    (68, 'Birga qaysi shaharda bir hafta yashardik?', 'In which city should we live for a week?'),
    (69, 'Bugun eshitgan eng yaxshi gapingiz qaysi?', 'What is the best thing you heard today?'),
    (70, 'Qachon sizga yolg‘iz qolish kerak bo‘ladi?', 'When do you need time alone?'),
    (71, 'Men qaysi ishda sizga ko‘proq yordam bersam bo‘ladi?', 'What could I help you with more?'),
    (72, 'Farzandlarga nimani albatta o‘rgatish kerak?', 'What should children definitely be taught?'),
    (73, 'Qaysi bayram siz uchun eng aziz?', 'Which holiday is dearest to you?'),
    (74, 'Biz haqimizda film olinsa, nomi nima bo‘lardi?', 'If there were a film about us, what would it be called?'),
    (75, 'Oxirgi marta nimadan ta’sirlangansiz?', 'What moved you recently?'),
    (76, 'Sizni ertalab nima uyg‘otadi: choy, qahva yoki musiqa?', 'What wakes you up in the morning: tea, coffee or music?'),
    (77, 'Qaysi so‘zlarni mendan tez-tez eshitishni xohlaysiz?', 'Which words would you like to hear from me more often?'),
    (78, 'Qaysi muammoni birga yaxshi hal qilganmiz?', 'Which problem did we solve well together?'),
    (79, 'Qayerda qarilik gashtini surgan bo‘lardik?', 'Where would we enjoy our old age?'),
    (80, 'Sizga hozir qaysi mavsumiy meva yoqadi?', 'Which fruit of the season do you like right now?'),
    (81, 'Kichkina uy hayvonimiz bo‘lsa, ismi nima bo‘lardi?', 'If we had a small pet, what would its name be?'),
    (82, 'Bu oy nima uchun minnatdorsiz?', 'What are you grateful for this month?'),
    (83, 'Qaysi ishni doim keyinga surasiz?', 'What do you always put off?'),
    (84, 'Siz haqingizda ko‘pchilik bilmaydigan narsa nima?', 'What is something few people know about you?'),
    (85, 'Meni birinchi marta qachon sog‘ingansiz?', 'When did you first miss me?'),
    (86, 'Birga nima ekardik: gul, daraxt yoki ko‘kat?', 'What would we plant together: flowers, a tree or herbs?'),
    (87, 'Qaysi libosim sizga yoqadi?', 'Which outfit of mine do you like?'),
    (88, 'Yulduzlarga qarab nimani o‘ylaysiz?', 'What do you think about when you look at the stars?'),
    (89, 'Janjaldan keyin yarashishning eng yaxshi yo‘li qaysi?', 'What is the best way to make up after an argument?'),
    (90, 'Bugun men uchun bitta tilak tilang.', 'Make one wish for me today.'),
    (91, 'Bir yil oldingi o‘zingizga nima degan bo‘lardingiz?', 'What would you tell yourself a year ago?'),
    (92, 'Qaysi hunarni birga o‘rganardik?', 'Which craft should we learn together?'),
    (93, 'Sizga eng qulay suhbat qayerda bo‘ladi?', 'Where do we have our best talks?'),
    (94, 'Qaysi odat sizga sog‘liq beradi?', 'Which habit keeps you healthy?'),
    (95, 'Birinchi maoshingizga nima olgansiz?', 'What did you buy with your first pay?'),
    (96, 'Ertaga meni nima bilan xursand qilardingiz?', 'How would you make me happy tomorrow?'),
    (97, 'Siz uchun muvaffaqiyat nima?', 'What does success mean to you?'),
    (98, 'Qaysi yo‘lda birga piyoda yurishni yoqtirasiz?', 'Which road do you like us to walk together?'),
    (99, 'Biz haqimizda nimani hech qachon unutmaysiz?', 'What will you never forget about us?'),
    (100, 'Bugun menga nima demoqchisiz?', 'What would you like to tell me today?')
ON CONFLICT (id) DO NOTHING;
