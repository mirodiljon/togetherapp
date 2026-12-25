-- Voice messages: a message may carry a short recording. Old messages stay as
-- they are, and running the file a second time changes nothing.

-- 1. How long the recording is, so the app can show it before downloading.
--    Empty for every other kind of message.
ALTER TABLE public.messages ADD COLUMN IF NOT EXISTS media_duration_ms integer;

ALTER TABLE public.messages DROP CONSTRAINT IF EXISTS messages_media_type_check;
ALTER TABLE public.messages ADD CONSTRAINT messages_media_type_check
    CHECK (media_type = ANY (ARRAY['text', 'image', 'video', 'audio']));

ALTER TABLE public.messages DROP CONSTRAINT IF EXISTS messages_media_type_consistency;
ALTER TABLE public.messages ADD CONSTRAINT messages_media_type_consistency
    CHECK ((media_type = 'text' AND media_url IS NULL)
        OR (media_type = ANY (ARRAY['image', 'video', 'audio']) AND media_url IS NOT NULL));

-- The app stops at two minutes. A little more is allowed for a slow phone.
ALTER TABLE public.messages DROP CONSTRAINT IF EXISTS messages_media_duration_check;
ALTER TABLE public.messages ADD CONSTRAINT messages_media_duration_check
    CHECK (CASE WHEN media_type = 'audio'
                THEN media_duration_ms IS NOT NULL AND media_duration_ms BETWEEN 1 AND 130000
                ELSE media_duration_ms IS NULL END);

-- 2. The same rule as for pictures: only one's own file, in one's own pair.
ALTER POLICY messages_insert_as_sender ON public.messages WITH CHECK (
    sender_id = auth.uid() AND couple_id = public.get_my_couple_id() AND is_read = false AND read_at IS NULL
    AND ((media_type = 'text' AND media_url IS NULL)
      OR (media_type = ANY (ARRAY['image', 'video', 'audio'])
          AND media_url ~ ('^' || couple_id::text || '/' || sender_id::text || '_[0-9]+\.[A-Za-z0-9]{1,10}$'))));

-- 3. The private folder for chat files accepts sound too. Who may read, add
--    and delete files there stays as it was.
UPDATE storage.buckets
SET allowed_mime_types = allowed_mime_types || ARRAY(
    SELECT added.type
    FROM unnest(ARRAY['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac']) WITH ORDINALITY AS added (type, position)
    WHERE added.type <> ALL (allowed_mime_types)
    ORDER BY added.position)
WHERE id = 'chat-attachments'
  AND NOT allowed_mime_types @> ARRAY['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac'];
