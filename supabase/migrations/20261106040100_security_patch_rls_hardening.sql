DROP POLICY IF EXISTS memories_delete_as_member ON public.memories;

CREATE POLICY memories_delete_as_member
    ON public.memories
    FOR DELETE TO authenticated
    USING (
        user_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    );

DROP POLICY IF EXISTS messages_delete_own ON public.messages;

CREATE POLICY messages_delete_own
    ON public.messages
    FOR DELETE TO authenticated
    USING (
        sender_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
        AND created_at >= now() - INTERVAL '5 minutes'
    );

DROP POLICY IF EXISTS app_notifications_mark_read ON public.app_notifications;

CREATE POLICY app_notifications_mark_read
    ON public.app_notifications
    FOR UPDATE TO authenticated
    USING (
        recipient_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    )
    WITH CHECK (
        recipient_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
        AND read_at IS NOT NULL
        AND read_at >= now() - INTERVAL '1 minute'
    );