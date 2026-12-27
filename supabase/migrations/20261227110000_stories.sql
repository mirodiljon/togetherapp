-- Stories: a photo with a few words, or a few words alone, that my partner
-- sees and that goes on its own after 24 hours. Only the two of us ever see
-- it. Running this a second time changes nothing, and it touches no older row.

-- 1. The stories. The photo lives in the private 'memories' folder, under the
--    same couple/owner path as a memory, so the storage rules already cover
--    it. seen_at is set the first time my partner opens it.
CREATE TABLE IF NOT EXISTS public.stories (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    couple_id uuid NOT NULL,
    user_id uuid NOT NULL,
    image_url text,
    caption text,
    seen_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL DEFAULT (now() + '24:00:00'::interval),
    CONSTRAINT stories_pkey PRIMARY KEY (id),
    CONSTRAINT stories_couple_id_fkey FOREIGN KEY (couple_id)
        REFERENCES public.couples(id) ON DELETE CASCADE,
    CONSTRAINT stories_user_id_fkey FOREIGN KEY (user_id)
        REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT stories_caption_check CHECK (caption IS NULL OR length(caption) <= 2000),
    -- A story has a photo, or words, or both. Never nothing.
    CONSTRAINT stories_has_content CHECK (
        image_url IS NOT NULL
        OR (caption IS NOT NULL AND length(btrim(caption)) > 0)),
    CONSTRAINT stories_storage_path_format CHECK (
        image_url IS NULL
        OR image_url ~ '^[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}_[0-9]+\.[A-Za-z0-9]{1,10}$'::text)
);

CREATE INDEX IF NOT EXISTS stories_couple_created_idx
    ON public.stories USING btree (couple_id, created_at DESC);

ALTER TABLE public.stories ENABLE ROW LEVEL SECURITY;

-- 2. Both of us read a story that has not run out. We each add only our own,
--    with our own file, and we each remove only our own.
DROP POLICY IF EXISTS stories_select_active_couple ON public.stories;
CREATE POLICY stories_select_active_couple ON public.stories
    FOR SELECT TO authenticated
    USING (couple_id = public.get_my_couple_id() AND expires_at > now());

DROP POLICY IF EXISTS stories_insert_as_member ON public.stories;
CREATE POLICY stories_insert_as_member ON public.stories
    FOR INSERT TO authenticated
    WITH CHECK (
        user_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
        AND (image_url IS NULL
             OR image_url ~ ('^' || couple_id::text || '/' || user_id::text || '_[0-9]+\.[A-Za-z0-9]{1,10}$')));

DROP POLICY IF EXISTS stories_delete_own ON public.stories;
CREATE POLICY stories_delete_own ON public.stories
    FOR DELETE TO authenticated
    USING (user_id = auth.uid() AND couple_id = public.get_my_couple_id());

-- The caller sets only these columns; the time columns keep their defaults, so
-- nobody can post a story that outlives the day.
REVOKE ALL ON public.stories FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, DELETE ON public.stories TO authenticated;
GRANT INSERT (couple_id, user_id, image_url, caption) ON public.stories TO authenticated;

-- 3. My partner opening my story marks it seen, once. I can never mark my own,
--    and the column is not writable any other way.
CREATE OR REPLACE FUNCTION public.mark_story_seen(p_story_id uuid)
RETURNS void
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
    UPDATE public.stories
    SET seen_at = now()
    WHERE id = p_story_id
      AND couple_id = public.get_my_couple_id()
      AND user_id <> auth.uid()
      AND seen_at IS NULL;
$function$;

-- 4. Housekeeping: drop my pair's stories that have run out. The read rule
--    already hides them; this frees the rows. The photo file is removed by the
--    app that posted it; a file left behind stays private to the pair.
CREATE OR REPLACE FUNCTION public.delete_expired_stories()
RETURNS integer
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_couple_id uuid := public.get_my_couple_id();
    v_count integer;
BEGIN
    IF v_couple_id IS NULL THEN
        RETURN 0;
    END IF;
    WITH gone AS (
        DELETE FROM public.stories
        WHERE couple_id = v_couple_id AND expires_at <= now()
        RETURNING 1)
    SELECT count(*) INTO v_count FROM gone;
    RETURN v_count;
END;
$function$;

REVOKE ALL ON FUNCTION public.mark_story_seen(uuid),
    public.delete_expired_stories() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.mark_story_seen(uuid),
    public.delete_expired_stories() TO authenticated;

-- 5. Tell the app the server can do stories now.
CREATE OR REPLACE FUNCTION public.get_server_features() RETURNS text[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT array_remove(ARRAY[
        CASE WHEN to_regclass('public.daily_answers') IS NOT NULL THEN 'daily_question' END,
        CASE WHEN to_regclass('public.important_dates') IS NOT NULL THEN 'important_dates' END,
        CASE WHEN to_regprocedure('public.send_thinking_of_you()') IS NOT NULL THEN 'thinking_of_you' END,
        CASE WHEN to_regclass('public.notification_devices') IS NOT NULL THEN 'closed_notifications' END,
        CASE WHEN EXISTS (
            SELECT 1 FROM pg_attribute
            WHERE attrelid = 'public.messages'::regclass AND attname = 'media_duration_ms' AND NOT attisdropped
        ) THEN 'voice_messages' END,
        CASE WHEN to_regclass('public.wishes') IS NOT NULL THEN 'wish_list' END,
        CASE WHEN to_regprocedure('public.start_location_sharing(boolean)') IS NOT NULL
            THEN 'location_until_stopped' END,
        CASE WHEN to_regclass('public.stories') IS NOT NULL THEN 'stories' END
    ], NULL);
$function$;
