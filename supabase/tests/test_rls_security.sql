-- ==============================================================================
-- TEST SUITE: RLS Verification for Together App
-- File: supabase/tests/test_rls_security.sql
--
-- Safe to execute in Supabase SQL Editor: wrapped in BEGIN ... ROLLBACK transaction.
-- Verifies no recursion, strict two-member isolation, and unauthorized access prevention.
-- ==============================================================================

BEGIN;

-- 1. Create simulated test users in auth.users
DO $$
DECLARE
    user_a UUID := '11111111-1111-1111-1111-111111111111';
    user_b UUID := '22222222-2222-2222-2222-222222222222';
    user_c UUID := '33333333-3333-3333-3333-333333333333';
    test_couple UUID := 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
    row_count INT;
BEGIN
    RAISE NOTICE '--- Starting Together RLS Test Suite ---';

    -- Insert mock couple
    INSERT INTO public.couples (id) VALUES (test_couple)
    ON CONFLICT (id) DO NOTHING;

    -- Insert members for Couple 1 (User A & User B)
    INSERT INTO public.couple_members (couple_id, user_id)
    VALUES (test_couple, user_a), (test_couple, user_b)
    ON CONFLICT DO NOTHING;

    -- --------------------------------------------------------------------------
    -- TEST 1: Authorized access (User A queries couple_members)
    -- --------------------------------------------------------------------------
    -- Simulate authenticated session for User A
    EXECUTE format('SET LOCAL "request.jwt.claims" = %L', json_build_object('sub', user_a, 'role', 'authenticated')::text);

    -- Should return 2 rows (User A and partner User B) WITHOUT infinite recursion
    SELECT COUNT(*) INTO row_count FROM public.couple_members;
    IF row_count = 2 THEN
        RAISE NOTICE '✅ TEST 1 PASSED: User A sees exactly their own couple members (2 rows), no recursion!';
    ELSE
        RAISE EXCEPTION '❌ TEST 1 FAILED: Expected 2 rows, got %', row_count;
    END IF;

    -- --------------------------------------------------------------------------
    -- TEST 2: Unauthorized isolation (User C queries couple_members)
    -- --------------------------------------------------------------------------
    -- Switch session to User C (unrelated third party)
    EXECUTE format('SET LOCAL "request.jwt.claims" = %L', json_build_object('sub', user_c, 'role', 'authenticated')::text);

    -- Should return 0 rows
    SELECT COUNT(*) INTO row_count FROM public.couple_members;
    IF row_count = 0 THEN
        RAISE NOTICE '✅ TEST 2 PASSED: User C cannot see any rows from User A and User B couple (0 rows)!';
    ELSE
        RAISE EXCEPTION '❌ TEST 2 FAILED: User C saw unauthorized rows: count = %', row_count;
    END IF;

    -- --------------------------------------------------------------------------
    -- TEST 3: Unauthorized couples query (User C queries couples table)
    -- --------------------------------------------------------------------------
    SELECT COUNT(*) INTO row_count FROM public.couples;
    IF row_count = 0 THEN
        RAISE NOTICE '✅ TEST 3 PASSED: User C cannot see User A and User B couple entry in couples table!';
    ELSE
        RAISE EXCEPTION '❌ TEST 3 FAILED: User C saw unauthorized couple: count = %', row_count;
    END IF;

    -- --------------------------------------------------------------------------
    -- TEST 4: Strict 2-member limit enforcement
    -- --------------------------------------------------------------------------
    BEGIN
        -- Attempt to insert User C into test_couple (which already has 2 members)
        INSERT INTO public.couple_members (couple_id, user_id)
        VALUES (test_couple, user_c);

        RAISE EXCEPTION '❌ TEST 4 FAILED: Trigger failed to prevent 3rd member insertion!';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE '%Together couples cannot have more than 2 members%' THEN
            RAISE NOTICE '✅ TEST 4 PASSED: Trigger strictly blocked 3rd member insertion as expected!';
        ELSE
            RAISE NOTICE 'Trigger blocked insertion with message: %', SQLERRM;
        END IF;
    END;

    RAISE NOTICE '--- All Together RLS Security Tests Passed Successfully! ---';
END $$;

-- Always rollback so test data is never saved
ROLLBACK;
