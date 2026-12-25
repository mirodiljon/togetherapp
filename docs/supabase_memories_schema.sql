-- ==============================================================================
-- TOGETHER APP: SHARED MEMORIES SCHEMA
-- File: docs/supabase_memories_schema.sql
-- LEGACY: Superseded by supabase/migrations/20261105160000_together_backend_baseline.sql.
-- Do not apply this script to a current Together or production database.
-- Run in Supabase SQL Editor (https://supabase.com/dashboard)
-- ==============================================================================

-- 1. Create memories table
CREATE TABLE IF NOT EXISTS public.memories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    image_url TEXT NOT NULL,
    caption TEXT,
    memory_date DATE DEFAULT CURRENT_DATE NOT NULL,
    is_favorite BOOLEAN DEFAULT FALSE NOT NULL,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()) NOT NULL
);

-- Performance indices
CREATE INDEX IF NOT EXISTS idx_memories_couple_date 
ON public.memories (couple_id, memory_date DESC);

CREATE INDEX IF NOT EXISTS idx_memories_couple_fav 
ON public.memories (couple_id, is_favorite);

-- 2. Row Level Security (RLS)
ALTER TABLE public.memories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Couple members can select memories" ON public.memories;
DROP POLICY IF EXISTS "memories_select_policy" ON public.memories;
CREATE POLICY "memories_select_policy"
ON public.memories FOR SELECT
TO authenticated
USING (
    couple_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "Couple members can insert memories" ON public.memories;
DROP POLICY IF EXISTS "memories_insert_policy" ON public.memories;
CREATE POLICY "memories_insert_policy"
ON public.memories FOR INSERT
TO authenticated
WITH CHECK (
    user_id = auth.uid() 
    AND couple_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "Couple members can update memories" ON public.memories;
DROP POLICY IF EXISTS "memories_update_policy" ON public.memories;
CREATE POLICY "memories_update_policy"
ON public.memories FOR UPDATE
TO authenticated
USING (
    couple_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "Couple members can delete memories" ON public.memories;
DROP POLICY IF EXISTS "memories_delete_policy" ON public.memories;
CREATE POLICY "memories_delete_policy"
ON public.memories FOR DELETE
TO authenticated
USING (
    couple_id = public.get_my_couple_id()
);

-- 3. Enable Realtime updates
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND schemaname = 'public' 
        AND tablename = 'memories'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.memories;
    END IF;
END $$;

-- 4. Storage Bucket for memories
INSERT INTO storage.buckets (id, name, public)
VALUES ('memories', 'memories', false)
ON CONFLICT (id) DO UPDATE SET public = false;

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
