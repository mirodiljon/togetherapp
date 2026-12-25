DO $$
BEGIN
    IF to_regclass('public.memories') IS NOT NULL THEN
        UPDATE public.memories
        SET image_url = substring(
            image_url FROM '/storage/v1/object/public/memories/(.*)$'
        )
        WHERE image_url LIKE '%/storage/v1/object/public/memories/%';
    END IF;
END;
$$;

INSERT INTO storage.buckets (id, name, public)
VALUES ('memories', 'memories', FALSE)
ON CONFLICT (id) DO UPDATE SET public = FALSE;

DROP POLICY IF EXISTS "Authenticated users can upload memories" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can view memories" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can delete memories" ON storage.objects;
DROP POLICY IF EXISTS "memories_pair_insert" ON storage.objects;
DROP POLICY IF EXISTS "memories_pair_select" ON storage.objects;
DROP POLICY IF EXISTS "memories_pair_delete" ON storage.objects;

CREATE POLICY "memories_pair_insert"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'memories'
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
);

CREATE POLICY "memories_pair_select"
ON storage.objects FOR SELECT
TO authenticated
USING (
    bucket_id = 'memories'
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
);

CREATE POLICY "memories_pair_delete"
ON storage.objects FOR DELETE
TO authenticated
USING (
    bucket_id = 'memories'
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
);
