-- Small helpers for the tests. Every check runs as the real "authenticated" or
-- "anon" database role with a signed-in user id, exactly as a request from the
-- app does. A test run as the table owner would skip Row Level Security.

SET client_min_messages = warning;
CREATE SCHEMA IF NOT EXISTS tests;
RESET client_min_messages;
GRANT USAGE ON SCHEMA tests TO anon, authenticated;

CREATE OR REPLACE FUNCTION tests.uid(p_name TEXT) RETURNS UUID
LANGUAGE sql IMMUTABLE AS $$
    SELECT md5('together-test-user:' || p_name)::UUID;
$$;

CREATE OR REPLACE FUNCTION tests.add_user(p_name TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO auth.users (id, email)
    VALUES (tests.uid(p_name), p_name || '@example.test');
    -- The profile row itself comes from the sign-up trigger.
    UPDATE public.profiles
    SET display_name = p_name,
        phone_number = '+998000000000',
        avatar_path = tests.uid(p_name) || '/avatar_1.jpg'
    WHERE id = tests.uid(p_name);
END;
$$;

CREATE OR REPLACE FUNCTION tests.as_user(p_name TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM set_config(
        'request.jwt.claims',
        json_build_object('sub', tests.uid(p_name), 'role', 'authenticated')::TEXT,
        TRUE
    );
    PERFORM set_config('role', 'authenticated', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION tests.as_visitor() RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM set_config('request.jwt.claims', '{"role":"anon"}', TRUE);
    PERFORM set_config('role', 'anon', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION tests.as_admin() RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM set_config('request.jwt.claims', '', TRUE);
    PERFORM set_config('role', 'none', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION tests.ok(p_passed BOOLEAN, p_label TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    IF p_passed IS NOT TRUE THEN
        RAISE EXCEPTION 'NOT OK - %', p_label;
    END IF;
    RAISE NOTICE 'ok - %', p_label;
END;
$$;

-- The statement must be refused for missing rights (42501). Any other error, for
-- example a typing mistake in the test, fails the test.
CREATE OR REPLACE FUNCTION tests.refused(p_sql TEXT, p_label TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'ok - %', p_label;
        RETURN;
    END;
    RAISE EXCEPTION 'NOT OK - % (the statement was allowed)', p_label;
END;
$$;

-- The statement must stop with an error whose text contains p_message.
CREATE OR REPLACE FUNCTION tests.fails_with(
    p_sql TEXT, p_message TEXT, p_label TEXT
) RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_message TEXT;
BEGIN
    BEGIN
        EXECUTE p_sql;
    EXCEPTION WHEN OTHERS THEN
        v_message := SQLERRM;
    END;
    IF v_message IS NULL OR POSITION(p_message IN v_message) = 0 THEN
        RAISE EXCEPTION 'NOT OK - % (got: %)', p_label, COALESCE(v_message, 'no error');
    END IF;
    RAISE NOTICE 'ok - %', p_label;
END;
$$;

CREATE OR REPLACE FUNCTION tests.changes(p_sql TEXT, p_rows INT, p_label TEXT) RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_rows INT;
BEGIN
    EXECUTE p_sql;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    PERFORM tests.ok(v_rows = p_rows, p_label || ' (' || v_rows || ' rows)');
END;
$$;

CREATE OR REPLACE FUNCTION tests.make_pair(p_owner TEXT, p_requester TEXT) RETURNS UUID
LANGUAGE plpgsql AS $$
DECLARE
    v_code TEXT;
    v_request UUID;
    v_couple UUID;
BEGIN
    PERFORM tests.as_user(p_owner);
    SELECT code INTO v_code FROM public.create_pair_invite();
    PERFORM tests.as_user(p_requester);
    v_request := public.request_pairing(v_code);
    PERFORM tests.as_user(p_owner);
    v_couple := public.approve_pair_request(v_request);
    PERFORM tests.as_admin();
    RETURN v_couple;
END;
$$;

-- Every table that holds people's content, and one value for all rows of a table.
CREATE OR REPLACE FUNCTION tests.data_tables() RETURNS SETOF TEXT
LANGUAGE sql STABLE AS $$
    SELECT format('%I.%I', schemaname, tablename) FROM pg_tables
    WHERE schemaname = 'public' OR (schemaname, tablename) IN (('storage', 'objects'), ('storage', 'buckets'));
$$;

-- An empty new column does not count as a change.
CREATE OR REPLACE FUNCTION tests.fingerprint(p_table TEXT) RETURNS TEXT
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_result TEXT;
BEGIN
    EXECUTE format(
        'SELECT COUNT(*) || '':'' || COALESCE(md5(string_agg(r, ''|'' ORDER BY r)), '''')
         FROM (SELECT jsonb_strip_nulls(to_jsonb(t))::TEXT AS r FROM %s AS t) AS rows',
        p_table
    ) INTO v_result;
    RETURN v_result;
END;
$$;

GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO anon, authenticated;
