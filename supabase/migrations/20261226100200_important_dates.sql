-- Important dates: birthdays, anniversaries and other days the two people count
-- down to. One new table. Both people can add, change and delete every date of
-- their own pair. No existing table or row is changed, and running the file a
-- second time changes nothing.

CREATE TABLE IF NOT EXISTS public.important_dates (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id uuid NOT NULL REFERENCES public.couples (id) ON DELETE CASCADE,
    author_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE CASCADE,
    title text NOT NULL CHECK (length(btrim(title)) > 0 AND length(title) <= 80),
    kind text NOT NULL DEFAULT 'other' CHECK (kind = ANY (ARRAY['birthday', 'anniversary', 'other'])),
    event_date date NOT NULL CHECK (event_date BETWEEN DATE '1900-01-01' AND DATE '2100-12-31'),
    repeats_yearly boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS important_dates_couple_idx ON public.important_dates (couple_id);
CREATE INDEX IF NOT EXISTS important_dates_author_idx ON public.important_dates (author_id);

ALTER TABLE public.important_dates ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.important_dates FROM PUBLIC, anon, authenticated;
GRANT SELECT, DELETE ON public.important_dates TO authenticated;
GRANT INSERT (couple_id, author_id, title, kind, event_date, repeats_yearly) ON public.important_dates TO authenticated;
GRANT UPDATE (title, kind, event_date, repeats_yearly) ON public.important_dates TO authenticated;

DROP POLICY IF EXISTS important_dates_select_pair ON public.important_dates;
CREATE POLICY important_dates_select_pair ON public.important_dates FOR SELECT TO authenticated
    USING (couple_id = (SELECT public.get_my_couple_id()));
DROP POLICY IF EXISTS important_dates_insert_pair ON public.important_dates;
CREATE POLICY important_dates_insert_pair ON public.important_dates FOR INSERT TO authenticated
    WITH CHECK (author_id = (SELECT auth.uid()) AND couple_id = (SELECT public.get_my_couple_id()));
DROP POLICY IF EXISTS important_dates_update_pair ON public.important_dates;
CREATE POLICY important_dates_update_pair ON public.important_dates FOR UPDATE TO authenticated
    USING (couple_id = (SELECT public.get_my_couple_id()))
    WITH CHECK (couple_id = (SELECT public.get_my_couple_id()));
DROP POLICY IF EXISTS important_dates_delete_pair ON public.important_dates;
CREATE POLICY important_dates_delete_pair ON public.important_dates FOR DELETE TO authenticated
    USING (couple_id = (SELECT public.get_my_couple_id()));

CREATE OR REPLACE TRIGGER important_dates_set_updated_at BEFORE UPDATE ON public.important_dates
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.notify_partner_of_important_date() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
    PERFORM public.enqueue_partner_notification(NEW.couple_id, NEW.author_id, 'date', NEW.id);
    RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.notify_partner_of_important_date() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE TRIGGER important_dates_notify_partner AFTER INSERT ON public.important_dates
    FOR EACH ROW EXECUTE FUNCTION public.notify_partner_of_important_date();

-- A date added on one phone appears on the other at once.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'important_dates'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.important_dates;
    END IF;
END;
$$;
