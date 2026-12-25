-- Fix: users could not save notification preferences.
--
-- 20261111000000_notification_preferences.sql added the
-- profiles.notification_preferences column, but the profiles table uses
-- COLUMN-LEVEL grants (see 20261106040000_idempotent_backend_schema.sql):
--   GRANT UPDATE (display_name, bio, phone_number, emoji_status, avatar_path,
--                 updated_at) ON public.profiles TO authenticated;
-- notification_preferences was never added to that list, so every UPDATE
-- from the app failed with "permission denied" (42501) and the Settings
-- screen rolled the switch back.
--
-- That migration also created an extra UPDATE policy that is identical to the
-- existing profiles_update_self policy (id = auth.uid()). It adds nothing,
-- so it is removed to keep the policy list simple. Row access is unchanged:
-- a user can still update only their own profile row.
--
-- This migration is idempotent and safe to run more than once.

GRANT UPDATE (notification_preferences) ON public.profiles TO authenticated;

DROP POLICY IF EXISTS profiles_update_notification_preferences ON public.profiles;
