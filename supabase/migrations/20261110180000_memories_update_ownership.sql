-- Memories UPDATE ownership enforcement
-- Only the memory owner (user_id = auth.uid()) within their active couple can update is_favorite

DROP POLICY IF EXISTS memories_update_favorite_as_member ON public.memories;

CREATE POLICY memories_update_favorite_as_member
    ON public.memories
    FOR UPDATE TO authenticated
    USING (
        user_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    )
    WITH CHECK (
        user_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    );
