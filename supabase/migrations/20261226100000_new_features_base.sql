-- The ground for the features added on December 26. It adds one function and
-- lets two people be told about more kinds of news. No table and no row is
-- changed, and running the file a second time changes nothing.

-- 1. More kinds of notifications. The two old kinds stay as they are.
ALTER TABLE public.app_notifications DROP CONSTRAINT IF EXISTS app_notifications_kind_check;
ALTER TABLE public.app_notifications ADD CONSTRAINT app_notifications_kind_check
    CHECK (kind = ANY (ARRAY['message', 'diary', 'question', 'date', 'thinking', 'wish']));

-- 2. Which of the new features this server already has. The app asks this once
--    and shows only what is there, so an app that is newer than its server
--    keeps working and simply shows less.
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
        CASE WHEN to_regclass('public.wishes') IS NOT NULL THEN 'wish_list' END
    ], NULL);
$function$;

REVOKE ALL ON FUNCTION public.get_server_features() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_server_features() TO authenticated;
