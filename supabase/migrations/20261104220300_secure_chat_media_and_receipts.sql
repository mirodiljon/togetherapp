CREATE OR REPLACE FUNCTION public.mark_messages_as_read(p_couple_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authenticated user is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL OR p_couple_id IS DISTINCT FROM v_couple_id THEN
        RAISE EXCEPTION 'You are not a member of this couple.'
            USING ERRCODE = '42501';
    END IF;

    UPDATE public.messages
    SET is_read = TRUE,
        read_at = NOW()
    WHERE couple_id = v_couple_id
      AND sender_id <> auth.uid()
      AND is_read = FALSE;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_messages_as_read(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_messages_as_read(UUID) TO authenticated;

DROP POLICY IF EXISTS "Couple members can update messages" ON public.messages;
DROP POLICY IF EXISTS "messages_update_policy" ON public.messages;
REVOKE UPDATE ON public.messages FROM authenticated;
REVOKE UPDATE (is_read, read_at) ON public.messages FROM authenticated;

INSERT INTO storage.buckets (id, name, public)
VALUES ('chat-attachments', 'chat-attachments', FALSE)
ON CONFLICT (id) DO UPDATE SET public = FALSE;

UPDATE public.messages
SET media_url = substring(
    media_url FROM '/storage/v1/object/public/chat-attachments/(.*)$'
)
WHERE media_url LIKE '%/storage/v1/object/public/chat-attachments/%';

DROP POLICY IF EXISTS "Authenticated users can upload chat media" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can view chat media" ON storage.objects;
DROP POLICY IF EXISTS "chat_attachments_pair_insert" ON storage.objects;
DROP POLICY IF EXISTS "chat_attachments_pair_select" ON storage.objects;

CREATE POLICY "chat_attachments_pair_insert"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'chat-attachments'
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
);

CREATE POLICY "chat_attachments_pair_select"
ON storage.objects FOR SELECT
TO authenticated
USING (
    bucket_id = 'chat-attachments'
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
);
