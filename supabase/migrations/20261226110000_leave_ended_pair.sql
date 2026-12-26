-- The last step after two people ended their pair. Until now both stayed tied
-- to the ended pair, and neither could pair again. Two functions and two rules
-- for files are added. No table and no row is changed, nothing is deleted by
-- running this file, and running it a second time changes nothing.
--
-- Each person leaves by an own, separate tap. Leaving deletes only the files
-- that this person sent. What the two wrote stays closed to both, and goes for
-- good when the second person leaves too. Nothing here opens the other
-- person's files, and nothing here can end a pair that is still active.

-- The ended pair this person is still tied to, or null.
CREATE OR REPLACE FUNCTION public.get_my_ended_couple_id() RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT cm.couple_id
    FROM public.couple_members AS cm
    JOIN public.couples AS c ON c.id = cm.couple_id
    WHERE cm.user_id = auth.uid() AND c.status = 'disconnecting';
$function$;

-- The files this person sent into the ended pair.
CREATE OR REPLACE FUNCTION public.my_ended_pair_files() RETURNS TABLE (bucket text, name text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
    SELECT o.bucket_id, o.name
    FROM storage.objects AS o
    WHERE o.bucket_id IN ('memories', 'chat-attachments')
      AND starts_with(o.name, public.get_my_ended_couple_id()::text || '/' || auth.uid()::text || '_');
$function$;

-- What the app shows before the person decides. Null when there is no ended pair.
CREATE OR REPLACE FUNCTION public.get_my_ended_pair() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_couple_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_ended_couple_id();
    IF v_couple_id IS NULL THEN
        RETURN NULL;
    END IF;
    RETURN jsonb_build_object(
        'partner_left', NOT EXISTS (
            SELECT 1 FROM public.couple_members AS cm
            WHERE cm.couple_id = v_couple_id AND cm.user_id <> auth.uid()
        ),
        'my_files', coalesce(
            (SELECT jsonb_agg(jsonb_build_object('bucket', f.bucket, 'name', f.name))
             FROM public.my_ended_pair_files() AS f),
            '[]'::jsonb
        )
    );
END;
$function$;

-- Lets this person go. The files have to be deleted first, because a file
-- without a pair could never be found again. False when there is nothing to
-- leave, so asking twice is harmless.
CREATE OR REPLACE FUNCTION public.leave_ended_pair() RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE
    v_user_id uuid := auth.uid();
    v_couple_id uuid;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_ended_couple_id();
    -- The lock keeps two people who leave at once in line, so that the second
    -- one sees that nobody is left.
    PERFORM 1 FROM public.couples AS c
    WHERE c.id = v_couple_id AND c.status = 'disconnecting' FOR UPDATE;
    IF NOT FOUND THEN
        RETURN false;
    END IF;
    IF EXISTS (SELECT 1 FROM public.my_ended_pair_files()) THEN
        RAISE EXCEPTION 'Files of the ended pair are still stored.' USING ERRCODE = '55000';
    END IF;

    DELETE FROM public.pair_invites WHERE owner_id = v_user_id;
    DELETE FROM public.shared_locations WHERE user_id = v_user_id AND couple_id = v_couple_id;
    DELETE FROM public.couple_presence WHERE user_id = v_user_id AND couple_id = v_couple_id;
    DELETE FROM public.couple_members WHERE user_id = v_user_id AND couple_id = v_couple_id;
    IF NOT EXISTS (SELECT 1 FROM public.couple_members AS cm WHERE cm.couple_id = v_couple_id) THEN
        DELETE FROM public.couples WHERE id = v_couple_id AND status = 'disconnecting';
    END IF;
    RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION
    public.get_my_ended_couple_id(), public.my_ended_pair_files(),
    public.get_my_ended_pair(), public.leave_ended_pair()
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
    public.get_my_ended_couple_id(), public.get_my_ended_pair(), public.leave_ended_pair()
TO authenticated;

-- A person may see and delete the files they sent into the ended pair, and only
-- those. Storage needs both rights to delete a file.
DROP POLICY IF EXISTS ended_pair_files_select_own ON storage.objects;
CREATE POLICY ended_pair_files_select_own ON storage.objects FOR SELECT TO authenticated USING (
    bucket_id IN ('memories', 'chat-attachments')
    AND starts_with(name, (SELECT public.get_my_ended_couple_id())::text || '/' || (SELECT auth.uid())::text || '_'));
DROP POLICY IF EXISTS ended_pair_files_delete_own ON storage.objects;
CREATE POLICY ended_pair_files_delete_own ON storage.objects FOR DELETE TO authenticated USING (
    bucket_id IN ('memories', 'chat-attachments')
    AND starts_with(name, (SELECT public.get_my_ended_couple_id())::text || '/' || (SELECT auth.uid())::text || '_'));
