-- The new migrations ran on a copy that already had content.

DO $$
BEGIN
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM tests.before) = 14
        AND NOT EXISTS (
            SELECT 1 FROM tests.before
            WHERE name <> 'storage.buckets' AND content IS DISTINCT FROM tests.fingerprint(name)
        ),
        'no row in any table was changed, added or removed'
    );
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM storage.buckets) = (SELECT COUNT(*) FROM tests.buckets_before)
        AND NOT EXISTS (
            SELECT 1 FROM tests.buckets_before AS old JOIN storage.buckets AS new USING (id)
            WHERE (old.name, old.public, old.file_size_limit) IS DISTINCT FROM (new.name, new.public, new.file_size_limit)
               OR new.allowed_mime_types IS DISTINCT FROM CASE
                    WHEN id = 'chat-attachments'
                    THEN old.allowed_mime_types || ARRAY['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac']
                    ELSE old.allowed_mime_types END
        ),
        'the file folders are as they were, only the chat takes sound too'
    );
    PERFORM tests.ok(
        NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname LIKE 'Avatar owner %'),
        'the three older photo rules are gone'
    );
    PERFORM tests.ok(
        NOT has_function_privilege('anon', 'public.rls_auto_enable()', 'EXECUTE')
        AND NOT has_function_privilege('authenticated', 'public.rls_auto_enable()', 'EXECUTE'),
        'the row level security helper cannot be called from outside'
    );
    CREATE TABLE public.new_table_test (id INT);
    PERFORM tests.ok(
        (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.new_table_test'::regclass),
        'and it still protects a new table by itself'
    );
    DROP TABLE public.new_table_test;

    PERFORM tests.as_user('birinchi');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM storage.objects) = 2 AND (SELECT COUNT(*) FROM public.messages) = 5,
        'the pair still sees its messages, photos and files'
    );
    PERFORM tests.refused(
        format('INSERT INTO storage.objects (bucket_id, name) VALUES (''avatars'', %L)',
               tests.uid('birinchi') || '/ichki/rasm.exe'),
        'a file that is not a profile photo is refused now'
    );
    PERFORM tests.changes(
        'DELETE FROM storage.objects WHERE bucket_id = ''avatars''', 1,
        'the owner can still delete the own profile photo'
    );
    PERFORM tests.as_admin();
END;
$$;
