CREATE TABLE IF NOT EXISTS public.messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    content TEXT,
    media_url TEXT,
    media_type TEXT NOT NULL DEFAULT 'text'
        CHECK (media_type IN ('text', 'image', 'video', 'audio', 'file')),
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_messages_couple_created
    ON public.messages (couple_id, created_at);

ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Couple members can select messages" ON public.messages;
DROP POLICY IF EXISTS "messages_select_policy" ON public.messages;
CREATE POLICY "Couple members can select messages"
ON public.messages FOR SELECT
TO authenticated
USING (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS "Couple members can insert messages" ON public.messages;
DROP POLICY IF EXISTS "messages_insert_policy" ON public.messages;
CREATE POLICY "Couple members can insert messages"
ON public.messages FOR INSERT
TO authenticated
WITH CHECK (
    sender_id = auth.uid()
    AND couple_id = public.get_my_couple_id()
);

DROP POLICY IF EXISTS "Couple members can update messages" ON public.messages;
DROP POLICY IF EXISTS "messages_update_policy" ON public.messages;
CREATE POLICY "Couple members can update messages"
ON public.messages FOR UPDATE
TO authenticated
USING (couple_id = public.get_my_couple_id())
WITH CHECK (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS "Sender can delete messages" ON public.messages;
DROP POLICY IF EXISTS "messages_delete_policy" ON public.messages;
CREATE POLICY "Sender can delete messages"
ON public.messages FOR DELETE
TO authenticated
USING (
    sender_id = auth.uid()
    AND couple_id = public.get_my_couple_id()
);

GRANT SELECT, INSERT, DELETE ON public.messages TO authenticated;
GRANT UPDATE (is_read, read_at) ON public.messages TO authenticated;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'messages'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;
    END IF;
END
$$;
