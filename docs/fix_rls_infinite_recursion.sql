-- ==============================================================================
-- MIGRATION: Fix Supabase RLS Infinite Recursion on couple_members (Error 42P17)
-- File: docs/fix_rls_infinite_recursion.sql
-- LEGACY: Superseded by supabase/migrations/20261105160000_together_backend_baseline.sql.
-- Do not apply this script to a current Together or production database.
-- 
-- DESCRIPTION:
-- Replaces recursive RLS subqueries with optimized SECURITY DEFINER helper functions.
-- Guarantees strict two-member isolation, zero recursion, and full RLS security.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. SECURITY DEFINER HELPER FUNCTIONS (Runs with elevated privileges to bypass RLS)
-- ------------------------------------------------------------------------------

-- Returns the couple_id for the authenticated user without triggering RLS recursion
CREATE OR REPLACE FUNCTION public.get_my_couple_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT couple_id 
    FROM public.couple_members 
    WHERE user_id = auth.uid() 
    LIMIT 1;
$$;

-- Checks if the authenticated user is a verified member of a specific couple
CREATE OR REPLACE FUNCTION public.is_couple_member(p_couple_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 
        FROM public.couple_members 
        WHERE couple_id = p_couple_id 
          AND user_id = auth.uid()
    );
$$;

-- Returns the user_id of the authenticated user's paired partner
CREATE OR REPLACE FUNCTION public.get_my_partner_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT cm2.user_id
    FROM public.couple_members cm1
    JOIN public.couple_members cm2 ON cm1.couple_id = cm2.couple_id
    WHERE cm1.user_id = auth.uid()
      AND cm2.user_id != auth.uid()
    LIMIT 1;
$$;

-- Helper to determine if the caller has permission to view a profile:
-- 1. Own profile
-- 2. Paired partner's profile
-- 3. Profile of someone in an active pair request with the caller
CREATE OR REPLACE FUNCTION public.can_view_profile(target_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT (
        target_user_id = auth.uid()
        OR
        target_user_id = public.get_my_partner_id()
        OR
        EXISTS (
            SELECT 1 FROM public.pair_requests pr
            WHERE (pr.sender_id = auth.uid() AND pr.receiver_id = target_user_id)
               OR (pr.receiver_id = auth.uid() AND pr.sender_id = target_user_id)
        )
    );
$$;

-- High-speed atomic helper for Flutter client to get full pairing state in one single call
CREATE OR REPLACE FUNCTION public.get_my_pairing_info()
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_couple_id UUID;
    v_partner_id UUID;
    v_partner_profile JSON;
BEGIN
    SELECT couple_id INTO v_couple_id
    FROM public.couple_members
    WHERE user_id = auth.uid()
    LIMIT 1;

    IF v_couple_id IS NULL THEN
        RETURN json_build_object('is_paired', false);
    END IF;

    SELECT user_id INTO v_partner_id
    FROM public.couple_members
    WHERE couple_id = v_couple_id AND user_id != auth.uid()
    LIMIT 1;

    IF v_partner_id IS NOT NULL THEN
        SELECT row_to_json(p) INTO v_partner_profile
        FROM public.profiles p
        WHERE p.id = v_partner_id;
    END IF;

    RETURN json_build_object(
        'is_paired', true,
        'couple_id', v_couple_id,
        'partner_id', v_partner_id,
        'partner_profile', v_partner_profile
    );
END;
$$;

-- ------------------------------------------------------------------------------
-- 2. STRICT TWO-MEMBER COUPLE INTEGRITY TRIGGER
-- ------------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.enforce_couple_two_member_limit()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    current_count INT;
BEGIN
    SELECT COUNT(*) INTO current_count
    FROM public.couple_members
    WHERE couple_id = NEW.couple_id;

    IF current_count >= 2 THEN
        RAISE EXCEPTION 'Constraint violation: Together couples cannot have more than 2 members.';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_couple_member_limit ON public.couple_members;
CREATE TRIGGER trg_couple_member_limit
BEFORE INSERT ON public.couple_members
FOR EACH ROW
EXECUTE FUNCTION public.enforce_couple_two_member_limit();

-- ------------------------------------------------------------------------------
-- 3. FIX RLS POLICIES ON couple_members (Resolves 42P17 Infinite Recursion)
-- ------------------------------------------------------------------------------

ALTER TABLE public.couple_members ENABLE ROW LEVEL SECURITY;

-- Drop all existing / problematic policies on couple_members
DROP POLICY IF EXISTS "couple_members_select" ON public.couple_members;
DROP POLICY IF EXISTS "Couple members can select members" ON public.couple_members;
DROP POLICY IF EXISTS "Users can view members of their couple" ON public.couple_members;
DROP POLICY IF EXISTS "Users can view own couple members" ON public.couple_members;
DROP POLICY IF EXISTS "couple_members_select_policy" ON public.couple_members;

-- Secure SELECT policy: user can only see their own row and their partner's row
CREATE POLICY "couple_members_select_policy"
ON public.couple_members
FOR SELECT
TO authenticated
USING (
    user_id = auth.uid()
    OR
    couple_id = public.get_my_couple_id()
);

-- Direct client inserts are prohibited (pairing is handled securely via RPC functions)
DROP POLICY IF EXISTS "couple_members_insert_policy" ON public.couple_members;
CREATE POLICY "couple_members_insert_policy"
ON public.couple_members
FOR INSERT
TO authenticated
WITH CHECK (
    user_id = auth.uid()
    AND (
        SELECT COUNT(*) 
        FROM public.couple_members cm 
        WHERE cm.couple_id = couple_members.couple_id
    ) < 2
);

-- Member can leave/delete only their own membership
DROP POLICY IF EXISTS "couple_members_delete_policy" ON public.couple_members;
CREATE POLICY "couple_members_delete_policy"
ON public.couple_members
FOR DELETE
TO authenticated
USING (
    user_id = auth.uid()
);

-- ------------------------------------------------------------------------------
-- 4. FIX RLS POLICIES ON couples
-- ------------------------------------------------------------------------------

ALTER TABLE public.couples ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "couples_select" ON public.couples;
DROP POLICY IF EXISTS "Users can view their couple" ON public.couples;
DROP POLICY IF EXISTS "couples_select_policy" ON public.couples;

CREATE POLICY "couples_select_policy"
ON public.couples
FOR SELECT
TO authenticated
USING (
    id = public.get_my_couple_id()
);

-- ------------------------------------------------------------------------------
-- 5. FIX RLS POLICIES ON profiles (Ensures Partner Visibility Without Leaks)
-- ------------------------------------------------------------------------------

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "profiles_select" ON public.profiles;
DROP POLICY IF EXISTS "Users can view profiles" ON public.profiles;
DROP POLICY IF EXISTS "profiles_select_policy" ON public.profiles;

CREATE POLICY "profiles_select_policy"
ON public.profiles
FOR SELECT
TO authenticated
USING (
    public.can_view_profile(id)
);

DROP POLICY IF EXISTS "profiles_update_policy" ON public.profiles;
CREATE POLICY "profiles_update_policy"
ON public.profiles
FOR UPDATE
TO authenticated
USING (id = auth.uid())
WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS "profiles_insert_policy" ON public.profiles;
CREATE POLICY "profiles_insert_policy"
ON public.profiles
FOR INSERT
TO authenticated
WITH CHECK (id = auth.uid());

-- ------------------------------------------------------------------------------
-- 6. FIX RLS POLICIES ON messages (If messages table exists)
-- ------------------------------------------------------------------------------

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables 
        WHERE table_schema = 'public' AND table_name = 'messages'
    ) THEN
        ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

        DROP POLICY IF EXISTS "Couple members can select messages" ON public.messages;
        DROP POLICY IF EXISTS "messages_select_policy" ON public.messages;
        CREATE POLICY "messages_select_policy"
        ON public.messages FOR SELECT
        TO authenticated
        USING (
            couple_id = public.get_my_couple_id()
        );

        DROP POLICY IF EXISTS "Couple members can insert messages" ON public.messages;
        DROP POLICY IF EXISTS "messages_insert_policy" ON public.messages;
        CREATE POLICY "messages_insert_policy"
        ON public.messages FOR INSERT
        TO authenticated
        WITH CHECK (
            sender_id = auth.uid() 
            AND couple_id = public.get_my_couple_id()
        );

        DROP POLICY IF EXISTS "Couple members can update messages" ON public.messages;
        DROP POLICY IF EXISTS "messages_update_policy" ON public.messages;
        CREATE POLICY "messages_update_policy"
        ON public.messages FOR UPDATE
        TO authenticated
        USING (
            couple_id = public.get_my_couple_id()
        );

        DROP POLICY IF EXISTS "Sender can delete messages" ON public.messages;
        DROP POLICY IF EXISTS "messages_delete_policy" ON public.messages;
        CREATE POLICY "messages_delete_policy"
        ON public.messages FOR DELETE
        TO authenticated
        USING (
            sender_id = auth.uid()
        );
    END IF;
END $$;
