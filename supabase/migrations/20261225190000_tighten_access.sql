-- Two leftovers from an earlier version of the project. No table and no row is
-- touched, and running the file a second time changes nothing.

-- 1. Three older rules for profile photos are still there next to the new ones.
--    Rules add up, so the older, looser ones win: they accept any file name and
--    any depth of folders. The avatars_* rules already cover what the app does.
DROP POLICY IF EXISTS "Avatar owner can view" ON storage.objects;
DROP POLICY IF EXISTS "Avatar owner can upload" ON storage.objects;
DROP POLICY IF EXISTS "Avatar owner can delete" ON storage.objects;

-- 2. This function runs by itself when a table is created. Nobody has to be able
--    to call it through the API.
DO $$
BEGIN
    IF to_regprocedure('public.rls_auto_enable()') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.rls_auto_enable()
            FROM PUBLIC, anon, authenticated, service_role;
    END IF;
END;
$$;
