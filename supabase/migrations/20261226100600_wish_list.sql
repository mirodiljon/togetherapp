-- The shared wish list: what the two people want to do together. One new
-- table. Both people can add, change, tick and delete every wish of their own
-- pair. No existing table or row is changed, and running the file a second
-- time changes nothing.

CREATE TABLE IF NOT EXISTS public.wishes (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id uuid NOT NULL REFERENCES public.couples (id) ON DELETE CASCADE,
    author_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE CASCADE,
    title text NOT NULL CHECK (length(btrim(title)) > 0 AND length(title) <= 160),
    is_done boolean NOT NULL DEFAULT false,
    done_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT wishes_done_at_check CHECK (is_done = (done_at IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS wishes_couple_idx ON public.wishes (couple_id);
CREATE INDEX IF NOT EXISTS wishes_author_idx ON public.wishes (author_id);

ALTER TABLE public.wishes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.wishes FROM PUBLIC, anon, authenticated;
GRANT SELECT, DELETE ON public.wishes TO authenticated;
GRANT INSERT (couple_id, author_id, title) ON public.wishes TO authenticated;
GRANT UPDATE (title, is_done) ON public.wishes TO authenticated;

DROP POLICY IF EXISTS wishes_select_pair ON public.wishes;
CREATE POLICY wishes_select_pair ON public.wishes FOR SELECT TO authenticated
    USING (couple_id = (SELECT public.get_my_couple_id()));
DROP POLICY IF EXISTS wishes_insert_pair ON public.wishes;
CREATE POLICY wishes_insert_pair ON public.wishes FOR INSERT TO authenticated
    WITH CHECK (author_id = (SELECT auth.uid()) AND couple_id = (SELECT public.get_my_couple_id()));
DROP POLICY IF EXISTS wishes_update_pair ON public.wishes;
CREATE POLICY wishes_update_pair ON public.wishes FOR UPDATE TO authenticated
    USING (couple_id = (SELECT public.get_my_couple_id()))
    WITH CHECK (couple_id = (SELECT public.get_my_couple_id()));
DROP POLICY IF EXISTS wishes_delete_pair ON public.wishes;
CREATE POLICY wishes_delete_pair ON public.wishes FOR DELETE TO authenticated
    USING (couple_id = (SELECT public.get_my_couple_id()));

-- The server's clock says when a wish came true, not a phone's.
CREATE OR REPLACE FUNCTION public.stamp_wish() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    IF NEW.is_done IS DISTINCT FROM OLD.is_done THEN
        NEW.done_at := CASE WHEN NEW.is_done THEN now() END;
    END IF;
    RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.stamp_wish() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE TRIGGER wishes_stamp BEFORE UPDATE ON public.wishes
    FOR EACH ROW EXECUTE FUNCTION public.stamp_wish();

-- The partner hears of a new wish, and of one that came true. Ticking the same
-- wish again and again leaves one unread notice, not a pile of them.
CREATE OR REPLACE FUNCTION public.notify_partner_of_wish() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_actor uuid := COALESCE(auth.uid(), NEW.author_id);
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM public.app_notifications
        WHERE kind = 'wish' AND reference_id = NEW.id AND actor_id = v_actor AND read_at IS NULL
    ) THEN
        PERFORM public.enqueue_partner_notification(NEW.couple_id, v_actor, 'wish', NEW.id);
    END IF;
    RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.notify_partner_of_wish() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE TRIGGER wishes_notify_partner AFTER INSERT ON public.wishes
    FOR EACH ROW EXECUTE FUNCTION public.notify_partner_of_wish();
CREATE OR REPLACE TRIGGER wishes_notify_partner_done AFTER UPDATE ON public.wishes
    FOR EACH ROW WHEN (NEW.is_done AND NOT OLD.is_done) EXECUTE FUNCTION public.notify_partner_of_wish();

-- A wish added or ticked on one phone changes on the other at once.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'wishes'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.wishes;
    END IF;
END;
$$;
