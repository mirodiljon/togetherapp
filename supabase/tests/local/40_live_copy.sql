-- Makes the test database look like the live project: the three older photo rules,
-- the helper that turns row level security on, and one pair with some content.

CREATE POLICY "Avatar owner can view" ON storage.objects FOR SELECT TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::TEXT);
CREATE POLICY "Avatar owner can upload" ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::TEXT);
CREATE POLICY "Avatar owner can delete" ON storage.objects FOR DELETE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::TEXT);

CREATE FUNCTION public.rls_auto_enable() RETURNS event_trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $$
DECLARE
    v_table RECORD;
BEGIN
    FOR v_table IN
        SELECT object_identity FROM pg_event_trigger_ddl_commands()
        WHERE command_tag = 'CREATE TABLE' AND schema_name = 'public'
    LOOP
        EXECUTE 'ALTER TABLE ' || v_table.object_identity || ' ENABLE ROW LEVEL SECURITY';
    END LOOP;
END;
$$;

DO $$
DECLARE
    v_couple UUID;
BEGIN
    PERFORM tests.add_user('birinchi');
    PERFORM tests.add_user('ikkinchi');
    v_couple := tests.make_pair('birinchi', 'ikkinchi');
    INSERT INTO public.messages (couple_id, sender_id, content, is_important)
    SELECT v_couple, tests.uid('birinchi'), 'Xabar ' || n, n = 3 FROM generate_series(1, 5) AS n;
    INSERT INTO public.memories (couple_id, user_id, image_url)
    VALUES (v_couple, tests.uid('ikkinchi'), v_couple || '/' || tests.uid('ikkinchi') || '_1.jpg');
    INSERT INTO public.shared_diary_entries (couple_id, author_id, body)
    VALUES (v_couple, tests.uid('birinchi'), 'Yozuv');
    INSERT INTO storage.objects (bucket_id, name) VALUES
        ('avatars', tests.uid('birinchi') || '/avatar_1.jpg'),
        ('memories', v_couple || '/' || tests.uid('ikkinchi') || '_1.jpg');
END;
$$;

-- What every table holds before the new migrations run.
CREATE TABLE tests.before AS
SELECT t.name, tests.fingerprint(t.name) AS content FROM tests.data_tables() AS t(name);
CREATE TABLE tests.buckets_before AS SELECT * FROM storage.buckets;
