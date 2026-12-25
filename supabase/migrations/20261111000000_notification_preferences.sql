-- Add notification preferences column to profiles table
-- Stores per-user notification preference settings as JSONB
-- Keys: notifications_push, notifications_chat, notifications_memory, notifications_general, notifications_sound
-- Values: boolean (true = enabled, false = disabled)

ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS notification_preferences JSONB NOT NULL DEFAULT '{}'::jsonb;

-- Allow authenticated users to update their own notification preferences
CREATE POLICY profiles_update_notification_preferences
    ON public.profiles
    FOR UPDATE TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());
