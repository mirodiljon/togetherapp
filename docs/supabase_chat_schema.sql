-- ==============================================================================
-- TOGETHER APP: REAL-TIME CHAT & ATTACHMENTS SCHEMA
-- Run this script in the Supabase SQL Editor (https://supabase.com/dashboard)
-- ==============================================================================

-- 1. Create the messages table
CREATE TABLE IF NOT EXISTS public.messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    content TEXT,
    media_url TEXT,
    media_type TEXT DEFAULT 'text' CHECK (media_type IN ('text', 'image', 'video', 'audio', 'file')),
    is_read BOOLEAN DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    is_deleted BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc', NOW()) NOT NULL
);

-- Index for high-performance message sorting and couple lookup
CREATE INDEX IF NOT EXISTS idx_messages_couple_created 
ON public.messages (couple_id, created_at DESC);

-- 2. Enable Row-Level Security (RLS)
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

-- 3. RLS Policies: strictly restricted to verified couple members only
DROP POLICY IF EXISTS "Couple members can select messages" ON public.messages;
CREATE POLICY "Couple members can select messages"
ON public.messages FOR SELECT
TO authenticated
USING (
    couple_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "Couple members can insert messages" ON public.messages;
CREATE POLICY "Couple members can insert messages"
ON public.messages FOR INSERT
TO authenticated
WITH CHECK (
    sender_id = auth.uid() AND
    couple_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "Couple members can update messages" ON public.messages;
CREATE POLICY "Couple members can update messages"
ON public.messages FOR UPDATE
TO authenticated
USING (
    couple_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "Sender can delete messages" ON public.messages;
CREATE POLICY "Sender can delete messages"
ON public.messages FOR DELETE
TO authenticated
USING (
    sender_id = auth.uid()
);

-- 4. Enable Supabase Realtime for messages table
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND schemaname = 'public' 
        AND tablename = 'messages'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;
    END IF;
END $$;

-- 5. RPC function to mark all unread messages as read
CREATE OR REPLACE FUNCTION public.mark_messages_as_read(p_couple_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    UPDATE public.messages
    SET is_read = TRUE,
        read_at = TIMEZONE('utc', NOW())
    WHERE couple_id = p_couple_id
      AND sender_id != auth.uid()
      AND is_read = FALSE;
END;
$$;

-- 6. Storage bucket for chat media (images, audio, videos)
INSERT INTO storage.buckets (id, name, public)
VALUES ('chat-attachments', 'chat-attachments', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Authenticated users can upload chat media" ON storage.objects;
CREATE POLICY "Authenticated users can upload chat media"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'chat-attachments');

DROP POLICY IF EXISTS "Authenticated users can view chat media" ON storage.objects;
CREATE POLICY "Authenticated users can view chat media"
ON storage.objects FOR SELECT
TO authenticated
USING (bucket_id = 'chat-attachments');
