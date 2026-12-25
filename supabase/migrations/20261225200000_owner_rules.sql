-- Brings over the owner rules that were written in November but never reached the
-- live project. Only rules change: no table and no row is touched, and running
-- the file a second time changes nothing. The app already works this way, so it
-- behaves the same before and after; from here on the database insists on it too.

-- 1. A message can be deleted for both people only by its sender, and only
--    within five minutes of sending it.
ALTER POLICY messages_delete_own ON public.messages
    USING (
        sender_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
        AND created_at >= now() - INTERVAL '5 minutes'
    );

-- 2. Only the person who added a memory can delete it or mark it as a favourite.
--    The partner keeps seeing it.
ALTER POLICY memories_delete_as_member ON public.memories
    USING (user_id = auth.uid() AND couple_id = public.get_my_couple_id());

ALTER POLICY memories_update_favorite_as_member ON public.memories
    USING (user_id = auth.uid() AND couple_id = public.get_my_couple_id())
    WITH CHECK (user_id = auth.uid() AND couple_id = public.get_my_couple_id());

-- 3. The photo itself follows the same rule. Without this the partner could not
--    delete the memory but could still delete its file.
ALTER POLICY memories_storage_delete_couple ON storage.objects
    USING (
        bucket_id = 'memories'
        AND cardinality(storage.foldername(name)) = 1
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::text
        AND storage.filename(name) LIKE auth.uid()::text || '\_%'
    );
