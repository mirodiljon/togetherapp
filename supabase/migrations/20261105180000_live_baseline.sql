-- ==============================================================================
-- Together: the whole database as it stood in the live project on 2026-11-05.
--
-- The live project was built by hand and has no migration history, so this file
-- describes it instead of changing it. It is for EMPTY databases only, such as a
-- test project or a local copy. A database that already has Together's tables is
-- left exactly as it is: the first block below stops the file with a message.
--
-- On the live project, record this file as done instead of running it:
--   supabase migration repair --status applied 20261105180000
-- ==============================================================================

DO $$
BEGIN
    IF to_regclass('public.couple_members') IS NOT NULL
       OR to_regclass('public.messages') IS NOT NULL
       OR to_regclass('public.profiles') IS NOT NULL THEN
        RAISE EXCEPTION 'This database already has Together''s tables, so nothing was changed.'
            USING HINT = 'Run: supabase migration repair --status applied 20261105180000';
    END IF;
END;
$$;

CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- ========== TABLES ==========
CREATE TABLE public.profiles (
    id uuid NOT NULL,
    display_name text NOT NULL DEFAULT ''::text,
    bio text,
    phone_number text,
    emoji_status text,
    avatar_path text,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT profiles_pkey PRIMARY KEY (id),
    CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT profiles_display_name_check CHECK (length(display_name) <= 120),
    CONSTRAINT profiles_bio_check CHECK (bio IS NULL OR length(bio) <= 2000),
    CONSTRAINT profiles_phone_number_check CHECK (phone_number IS NULL OR length(phone_number) <= 40),
    CONSTRAINT profiles_emoji_status_check CHECK (emoji_status IS NULL OR length(emoji_status) <= 64)
);

CREATE TABLE public.couples (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    status text NOT NULL DEFAULT 'active'::text,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT couples_pkey PRIMARY KEY (id),
    CONSTRAINT couples_status_check CHECK (status = ANY (ARRAY['active'::text, 'disconnecting'::text]))
);

CREATE TABLE public.couple_members (
    user_id uuid NOT NULL,
    couple_id uuid NOT NULL,
    joined_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT couple_members_pkey PRIMARY KEY (user_id),
    CONSTRAINT couple_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT couple_members_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE
);

CREATE TABLE public.pair_invites (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    owner_id uuid NOT NULL,
    code text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    used_at timestamptz,
    CONSTRAINT pair_invites_pkey PRIMARY KEY (id),
    CONSTRAINT pair_invites_code_key UNIQUE (code),
    CONSTRAINT pair_invites_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT pair_invites_code_check CHECK (code ~ '^[A-HJ-NP-Z2-9]{6}$'::text),
    CONSTRAINT pair_invites_expiration_after_creation CHECK (expires_at > created_at)
);

CREATE TABLE public.pair_requests (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    invite_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    receiver_id uuid NOT NULL,
    status text NOT NULL DEFAULT 'pending'::text,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pair_requests_pkey PRIMARY KEY (id),
    CONSTRAINT pair_requests_invite_id_fkey FOREIGN KEY (invite_id) REFERENCES public.pair_invites(id) ON DELETE CASCADE,
    CONSTRAINT pair_requests_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
    CONSTRAINT pair_requests_receiver_id_fkey FOREIGN KEY (receiver_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
    CONSTRAINT pair_requests_not_self CHECK (sender_id <> receiver_id),
    CONSTRAINT pair_requests_status_check CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]))
);

CREATE TABLE public.messages (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    couple_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    content text,
    media_url text,
    media_type text NOT NULL DEFAULT 'text'::text,
    is_read boolean NOT NULL DEFAULT false,
    read_at timestamptz,
    is_deleted boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    is_important boolean NOT NULL DEFAULT false,
    CONSTRAINT messages_pkey PRIMARY KEY (id),
    CONSTRAINT messages_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE,
    CONSTRAINT messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT messages_content_check CHECK (content IS NULL OR length(content) <= 20000),
    CONSTRAINT messages_media_type_check CHECK (media_type = ANY (ARRAY['text'::text, 'image'::text, 'video'::text])),
    CONSTRAINT messages_have_content_or_media CHECK (NULLIF(btrim(content), ''::text) IS NOT NULL OR media_url IS NOT NULL),
    CONSTRAINT messages_media_type_consistency CHECK ((media_type = 'text'::text AND media_url IS NULL) OR (media_type = ANY (ARRAY['image'::text, 'video'::text]) AND media_url IS NOT NULL)),
    CONSTRAINT messages_read_receipt_consistency CHECK ((NOT is_read AND read_at IS NULL) OR (is_read AND read_at IS NOT NULL))
);

CREATE TABLE public.memories (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    couple_id uuid NOT NULL,
    user_id uuid NOT NULL,
    image_url text NOT NULL,
    caption text,
    memory_date timestamptz NOT NULL DEFAULT now(),
    is_favorite boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT memories_pkey PRIMARY KEY (id),
    CONSTRAINT memories_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE,
    CONSTRAINT memories_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT memories_caption_check CHECK (caption IS NULL OR length(caption) <= 2000),
    CONSTRAINT memories_storage_path_format CHECK (image_url ~ '^[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}_[0-9]+\.[A-Za-z0-9]{1,10}$'::text)
);

CREATE TABLE public.shared_diary_entries (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    couple_id uuid NOT NULL,
    author_id uuid NOT NULL,
    title text NOT NULL DEFAULT ''::text,
    body text NOT NULL,
    entry_date date NOT NULL DEFAULT CURRENT_DATE,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT shared_diary_entries_pkey PRIMARY KEY (id),
    CONSTRAINT shared_diary_entries_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE,
    CONSTRAINT shared_diary_entries_author_id_fkey FOREIGN KEY (author_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT shared_diary_entries_title_check CHECK (length(title) <= 160),
    CONSTRAINT shared_diary_entries_body_check CHECK (length(body) <= 12000 AND length(btrim(body)) > 0)
);

CREATE TABLE public.shared_locations (
    user_id uuid NOT NULL,
    couple_id uuid NOT NULL,
    latitude double precision,
    longitude double precision,
    updated_at timestamptz NOT NULL DEFAULT now(),
    sharing_expires_at timestamptz NOT NULL DEFAULT (now() + '01:00:00'::interval),
    CONSTRAINT shared_locations_pkey PRIMARY KEY (user_id),
    CONSTRAINT shared_locations_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT shared_locations_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE,
    CONSTRAINT shared_locations_coordinate_pair CHECK ((latitude IS NULL AND longitude IS NULL) OR (latitude IS NOT NULL AND longitude IS NOT NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180))
);

CREATE TABLE public.couple_presence (
    user_id uuid NOT NULL,
    couple_id uuid NOT NULL,
    last_seen_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT couple_presence_pkey PRIMARY KEY (user_id),
    CONSTRAINT couple_presence_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT couple_presence_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE
);

CREATE TABLE public.app_notifications (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    couple_id uuid NOT NULL,
    recipient_id uuid NOT NULL,
    actor_id uuid NOT NULL,
    kind text NOT NULL,
    reference_id uuid NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    read_at timestamptz,
    CONSTRAINT app_notifications_pkey PRIMARY KEY (id),
    CONSTRAINT app_notifications_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE,
    CONSTRAINT app_notifications_recipient_id_fkey FOREIGN KEY (recipient_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT app_notifications_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES auth.users(id) ON DELETE CASCADE,
    CONSTRAINT app_notifications_kind_check CHECK (kind = ANY (ARRAY['message'::text, 'diary'::text]))
);

CREATE TABLE public.couple_disconnect_approvals (
    couple_id uuid NOT NULL,
    user_id uuid NOT NULL,
    requested_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT couple_disconnect_approvals_pkey PRIMARY KEY (couple_id, user_id),
    CONSTRAINT couple_disconnect_approvals_couple_id_fkey FOREIGN KEY (couple_id) REFERENCES public.couples(id) ON DELETE CASCADE,
    CONSTRAINT couple_disconnect_approvals_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);

-- ========== INDEXES (besides primary keys and unique constraints) ==========
CREATE INDEX app_notifications_recipient_unread_idx ON public.app_notifications USING btree (recipient_id, created_at DESC) WHERE (read_at IS NULL);
CREATE INDEX couple_members_couple_id_idx ON public.couple_members USING btree (couple_id);
CREATE INDEX couple_presence_couple_id_idx ON public.couple_presence USING btree (couple_id);
CREATE INDEX memories_couple_date_idx ON public.memories USING btree (couple_id, memory_date DESC, created_at DESC);
CREATE INDEX messages_couple_created_idx ON public.messages USING btree (couple_id, created_at);
CREATE INDEX messages_important_couple_idx ON public.messages USING btree (couple_id, created_at DESC) WHERE is_important;
CREATE INDEX pair_invites_owner_expiration_idx ON public.pair_invites USING btree (owner_id, expires_at DESC);
CREATE UNIQUE INDEX pair_requests_one_pending_per_sender_idx ON public.pair_requests USING btree (sender_id) WHERE (status = 'pending'::text);
CREATE INDEX pair_requests_receiver_status_created_idx ON public.pair_requests USING btree (receiver_id, status, created_at DESC);
CREATE INDEX shared_diary_entries_couple_date_idx ON public.shared_diary_entries USING btree (couple_id, entry_date DESC, created_at DESC);
CREATE INDEX shared_locations_couple_id_idx ON public.shared_locations USING btree (couple_id);

-- ========== GRANTS ==========
-- anon has nothing on any table. RLS is on for all 12 tables (not forced).
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon, authenticated, service_role;
GRANT SELECT ON public.couples TO service_role;
GRANT SELECT ON public.couples, public.couple_members, public.pair_requests, public.shared_locations, public.couple_presence, public.app_notifications TO authenticated;
GRANT SELECT, UPDATE ON public.profiles TO authenticated;
GRANT INSERT (id, display_name, bio, phone_number, emoji_status, avatar_path, updated_at) ON public.profiles TO authenticated;
GRANT UPDATE (display_name, bio, phone_number, emoji_status, avatar_path, updated_at) ON public.profiles TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.messages, public.memories, public.shared_diary_entries TO authenticated;
GRANT UPDATE (is_favorite) ON public.memories TO authenticated;
GRANT UPDATE (title, body, entry_date, updated_at) ON public.shared_diary_entries TO authenticated;
GRANT UPDATE (read_at) ON public.app_notifications TO authenticated;
-- pair_invites and couple_disconnect_approvals: no grant to authenticated, no policies, on purpose (RPC only).

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couples ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couple_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pair_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pair_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.memories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shared_diary_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shared_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couple_presence ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couple_disconnect_approvals ENABLE ROW LEVEL SECURITY;

-- ========== REALTIME ==========
ALTER TABLE public.messages REPLICA IDENTITY FULL;
ALTER TABLE public.memories REPLICA IDENTITY FULL;
ALTER TABLE public.shared_diary_entries REPLICA IDENTITY FULL;
ALTER TABLE public.shared_locations REPLICA IDENTITY FULL;
ALTER TABLE public.couple_presence REPLICA IDENTITY FULL;
ALTER TABLE public.app_notifications REPLICA IDENTITY FULL;
ALTER PUBLICATION supabase_realtime ADD TABLE
    public.messages, public.memories, public.shared_diary_entries,
    public.shared_locations, public.couple_presence, public.app_notifications;

-- ========== FUNCTIONS ==========
-- All owned by postgres. "app" = EXECUTE for authenticated only; "service" = service_role only; "internal" = no API role.

-- internal
CREATE OR REPLACE FUNCTION public.set_updated_at() RETURNS trigger LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $function$
BEGIN
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
END;
$function$;

-- internal
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
BEGIN
    INSERT INTO public.profiles (id, display_name)
    VALUES (NEW.id, coalesce(NEW.raw_user_meta_data ->> 'display_name', ''))
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$function$;

-- internal
CREATE OR REPLACE FUNCTION public.enforce_two_active_couple_members() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'pg_temp' AS $function$
DECLARE
    v_member_count INTEGER;
BEGIN
    -- Locking the couple row serializes inserts so concurrent joins cannot add a third member.
    PERFORM 1 FROM public.couples AS c
    WHERE c.id = NEW.couple_id AND c.status = 'active'
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'The couple is not active.' USING ERRCODE = '23514';
    END IF;
    SELECT count(*) INTO v_member_count FROM public.couple_members AS cm WHERE cm.couple_id = NEW.couple_id;
    IF v_member_count >= 2 THEN
        RAISE EXCEPTION 'A couple cannot have more than two members.' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.get_my_couple_id() RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
    -- SECURITY DEFINER avoids recursive evaluation of couple_members RLS.
    SELECT cm.couple_id
    FROM public.couple_members AS cm
    JOIN public.couples AS c ON c.id = cm.couple_id
    WHERE cm.user_id = auth.uid() AND c.status = 'active'
    LIMIT 1;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.get_my_partner_id() RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
    SELECT partner.user_id
    FROM public.couple_members AS mine
    JOIN public.couples AS c ON c.id = mine.couple_id AND c.status = 'active'
    JOIN public.couple_members AS partner ON partner.couple_id = mine.couple_id AND partner.user_id <> mine.user_id
    WHERE mine.user_id = auth.uid()
    LIMIT 1;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.is_active_couple_member(p_couple_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
    SELECT EXISTS (
        SELECT 1 FROM public.couple_members AS cm
        JOIN public.couples AS c ON c.id = cm.couple_id AND c.status = 'active'
        WHERE cm.couple_id = p_couple_id AND cm.user_id = auth.uid()
    );
$function$;

-- app
CREATE OR REPLACE FUNCTION public.is_my_partner(p_user_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
    SELECT EXISTS (
        SELECT 1 FROM public.couple_members AS mine
        JOIN public.couples AS c ON c.id = mine.couple_id AND c.status = 'active'
        JOIN public.couple_members AS partner ON partner.couple_id = mine.couple_id
        WHERE mine.user_id = auth.uid() AND partner.user_id = p_user_id AND partner.user_id <> mine.user_id
    );
$function$;

-- app
CREATE OR REPLACE FUNCTION public.get_my_pairing_info() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_couple_id UUID;
    v_partner_id UUID;
    v_partner_profile JSONB;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RETURN jsonb_build_object('is_paired', FALSE);
    END IF;
    SELECT cm.user_id INTO v_partner_id
    FROM public.couple_members AS cm
    WHERE cm.couple_id = v_couple_id AND cm.user_id <> auth.uid()
    LIMIT 1;
    IF v_partner_id IS NOT NULL THEN
        SELECT jsonb_build_object('id', p.id, 'display_name', p.display_name, 'bio', p.bio,
                                  'emoji_status', p.emoji_status, 'avatar_path', p.avatar_path)
        INTO v_partner_profile
        FROM public.profiles AS p WHERE p.id = v_partner_id;
    END IF;
    RETURN jsonb_build_object('is_paired', v_partner_id IS NOT NULL, 'couple_id', v_couple_id,
                              'partner_id', v_partner_id, 'partner_profile', v_partner_profile);
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.create_pair_invite() RETURNS TABLE(code text, expires_at timestamp with time zone) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'pg_temp' AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_random BYTEA;
    v_code TEXT;
    v_expires_at TIMESTAMPTZ := now() + INTERVAL '10 minutes';
    v_index INTEGER;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    PERFORM pg_advisory_xact_lock(pg_catalog.hashtextextended(v_user_id::TEXT, 0));
    IF EXISTS (SELECT 1 FROM public.couple_members WHERE user_id = v_user_id) THEN
        RAISE EXCEPTION 'You are already paired.' USING ERRCODE = '23514';
    END IF;
    UPDATE public.pair_invites SET used_at = coalesce(used_at, now())
    WHERE owner_id = v_user_id AND used_at IS NULL;
    UPDATE public.pair_requests SET status = 'rejected'
    WHERE receiver_id = v_user_id AND status = 'pending';
    LOOP
        v_random := extensions.gen_random_bytes(6);
        v_code := '';
        FOR v_index IN 0..5 LOOP
            v_code := v_code || pg_catalog.substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
                (pg_catalog.get_byte(v_random, v_index) & 31) + 1, 1);
        END LOOP;
        BEGIN
            INSERT INTO public.pair_invites (owner_id, code, expires_at)
            VALUES (v_user_id, v_code, v_expires_at);
            EXIT;
        EXCEPTION WHEN unique_violation THEN
            CONTINUE;
        END;
    END LOOP;
    RETURN QUERY SELECT v_code, v_expires_at;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.request_pairing(p_code text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_invite public.pair_invites%ROWTYPE;
    v_request_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    IF p_code IS NULL OR length(btrim(p_code)) <> 6 OR upper(btrim(p_code)) !~ '^[A-HJ-NP-Z2-9]{6}$' THEN
        RAISE EXCEPTION 'The invitation code is invalid or expired.' USING ERRCODE = '22023';
    END IF;
    PERFORM pg_advisory_xact_lock(pg_catalog.hashtextextended(v_user_id::TEXT, 0));
    IF EXISTS (SELECT 1 FROM public.couple_members WHERE user_id = v_user_id) THEN
        RAISE EXCEPTION 'You are already paired.' USING ERRCODE = '23514';
    END IF;
    SELECT pi.* INTO v_invite FROM public.pair_invites AS pi
    WHERE pi.code = upper(btrim(p_code)) AND pi.used_at IS NULL AND pi.expires_at > now()
    FOR UPDATE;
    IF NOT FOUND OR v_invite.owner_id = v_user_id THEN
        RAISE EXCEPTION 'The invitation code is invalid or expired.' USING ERRCODE = '22023';
    END IF;
    IF EXISTS (SELECT 1 FROM public.couple_members WHERE user_id = v_invite.owner_id) THEN
        RAISE EXCEPTION 'The invitation owner is already paired.' USING ERRCODE = '23514';
    END IF;
    SELECT pr.id INTO v_request_id FROM public.pair_requests AS pr
    WHERE pr.sender_id = v_user_id AND pr.receiver_id = v_invite.owner_id AND pr.status = 'pending';
    IF v_request_id IS NOT NULL THEN
        RETURN v_request_id;
    END IF;
    IF EXISTS (SELECT 1 FROM public.pair_requests AS pr WHERE pr.sender_id = v_user_id AND pr.status = 'pending') THEN
        RAISE EXCEPTION 'You already have a pending pairing request.' USING ERRCODE = '23505';
    END IF;
    INSERT INTO public.pair_requests (invite_id, sender_id, receiver_id)
    VALUES (v_invite.id, v_user_id, v_invite.owner_id)
    RETURNING id INTO v_request_id;
    RETURN v_request_id;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.list_pair_requests() RETURNS TABLE(request_id uuid, requester_id uuid, requester_name text, created_at timestamp with time zone) LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
    SELECT pr.id, pr.sender_id, coalesce(p.display_name, 'Together user'), pr.created_at
    FROM public.pair_requests AS pr
    LEFT JOIN public.profiles AS p ON p.id = pr.sender_id
    WHERE pr.receiver_id = auth.uid() AND pr.status = 'pending'
    ORDER BY pr.created_at DESC;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.approve_pair_request(p_request_id uuid) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_request public.pair_requests%ROWTYPE;
    v_invite public.pair_invites%ROWTYPE;
    v_couple_id UUID;
    v_first_lock TEXT;
    v_second_lock TEXT;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    SELECT pr.* INTO v_request FROM public.pair_requests AS pr WHERE pr.id = p_request_id FOR UPDATE;
    IF NOT FOUND OR v_request.receiver_id <> v_user_id OR v_request.status <> 'pending' THEN
        RAISE EXCEPTION 'The pairing request is unavailable.' USING ERRCODE = '42501';
    END IF;
    v_first_lock := least(v_user_id::TEXT, v_request.sender_id::TEXT);
    v_second_lock := greatest(v_user_id::TEXT, v_request.sender_id::TEXT);
    PERFORM pg_advisory_xact_lock(pg_catalog.hashtextextended(v_first_lock, 0));
    PERFORM pg_advisory_xact_lock(pg_catalog.hashtextextended(v_second_lock, 0));
    SELECT pi.* INTO v_invite FROM public.pair_invites AS pi WHERE pi.id = v_request.invite_id FOR UPDATE;
    IF NOT FOUND OR v_invite.owner_id <> v_user_id OR v_invite.used_at IS NOT NULL OR v_invite.expires_at <= now() THEN
        RAISE EXCEPTION 'The invitation code is invalid or expired.' USING ERRCODE = '23514';
    END IF;
    IF EXISTS (SELECT 1 FROM public.couple_members WHERE user_id IN (v_user_id, v_request.sender_id)) THEN
        RAISE EXCEPTION 'One of the users is already paired.' USING ERRCODE = '23514';
    END IF;
    INSERT INTO public.couples DEFAULT VALUES RETURNING id INTO v_couple_id;
    INSERT INTO public.couple_members (user_id, couple_id)
    VALUES (v_user_id, v_couple_id), (v_request.sender_id, v_couple_id);
    UPDATE public.pair_invites SET used_at = now()
    WHERE owner_id IN (v_user_id, v_request.sender_id) AND used_at IS NULL;
    UPDATE public.pair_requests
    SET status = CASE WHEN id = v_request.id THEN 'approved' ELSE 'rejected' END
    WHERE status = 'pending' AND id <> v_request.id
      AND (sender_id IN (v_user_id, v_request.sender_id) OR receiver_id IN (v_user_id, v_request.sender_id));
    UPDATE public.pair_requests SET status = 'approved' WHERE id = v_request.id;
    RETURN v_couple_id;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.reject_pair_request(p_request_id uuid) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_updated BOOLEAN;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    UPDATE public.pair_requests SET status = 'rejected'
    WHERE id = p_request_id AND receiver_id = auth.uid() AND status = 'pending';
    v_updated := FOUND;
    RETURN v_updated;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.mark_messages_as_read(p_couple_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL OR p_couple_id IS DISTINCT FROM v_couple_id THEN
        RAISE EXCEPTION 'You are not a member of this active couple.' USING ERRCODE = '42501';
    END IF;
    UPDATE public.messages SET is_read = TRUE, read_at = now()
    WHERE couple_id = v_couple_id AND sender_id <> v_user_id AND NOT is_read;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.set_message_important(p_message_id uuid, p_is_important boolean) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    changed_count INTEGER;
BEGIN
    IF auth.uid() IS NULL OR p_is_important IS NULL THEN
        RAISE EXCEPTION 'A signed-in user and valid importance value are required.';
    END IF;
    UPDATE public.messages SET is_important = p_is_important
    WHERE id = p_message_id AND couple_id = public.get_my_couple_id();
    GET DIAGNOSTICS changed_count = ROW_COUNT;
    RETURN changed_count = 1;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.update_my_presence() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    current_user_id UUID := auth.uid();
    current_couple_id UUID := public.get_my_couple_id();
BEGIN
    IF current_user_id IS NULL OR current_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active paired session is required.';
    END IF;
    INSERT INTO public.couple_presence (user_id, couple_id, last_seen_at)
    VALUES (current_user_id, current_couple_id, now())
    ON CONFLICT (user_id) DO UPDATE
    SET couple_id = EXCLUDED.couple_id, last_seen_at = EXCLUDED.last_seen_at;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.clear_my_presence() RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
    DELETE FROM public.couple_presence WHERE user_id = auth.uid();
$function$;

-- app
CREATE OR REPLACE FUNCTION public.start_my_location_sharing() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    INSERT INTO public.shared_locations (user_id, couple_id, updated_at, sharing_expires_at)
    VALUES (v_user_id, v_couple_id, now(), now() + interval '1 hour')
    ON CONFLICT (user_id) DO UPDATE SET
        couple_id = EXCLUDED.couple_id, latitude = NULL, longitude = NULL,
        sharing_expires_at = now() + interval '1 hour', updated_at = now();
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.stop_my_location_sharing() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    DELETE FROM public.shared_locations WHERE user_id = auth.uid();
END;
$function$;

-- app. Note: it does not check or extend sharing_expires_at.
CREATE OR REPLACE FUNCTION public.update_my_location(p_latitude double precision, p_longitude double precision) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    IF p_latitude IS NULL OR p_latitude NOT BETWEEN -90 AND 90
       OR p_longitude IS NULL OR p_longitude NOT BETWEEN -180 AND 180 THEN
        RAISE EXCEPTION 'Coordinates are outside the valid range.' USING ERRCODE = '22023';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    UPDATE public.shared_locations
    SET latitude = p_latitude, longitude = p_longitude, updated_at = now()
    WHERE user_id = auth.uid() AND couple_id = v_couple_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Location sharing has not been enabled.' USING ERRCODE = '42501';
    END IF;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.get_pair_disconnect_status() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RETURN jsonb_build_object('requested_by_me', FALSE, 'requested_by_partner', FALSE);
    END IF;
    RETURN jsonb_build_object(
        'requested_by_me', EXISTS (SELECT 1 FROM public.couple_disconnect_approvals AS a
            WHERE a.couple_id = v_couple_id AND a.user_id = v_user_id AND a.requested_at >= now() - INTERVAL '30 days'),
        'requested_by_partner', EXISTS (SELECT 1 FROM public.couple_disconnect_approvals AS a
            WHERE a.couple_id = v_couple_id AND a.user_id <> v_user_id AND a.requested_at >= now() - INTERVAL '30 days'));
END;
$function$;

-- app. When both approved, it only sets couples.status = 'disconnecting'; finalize_pair_disconnect does the rest.
CREATE OR REPLACE FUNCTION public.request_pair_disconnect() RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
    v_partner_approved BOOLEAN;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.' USING ERRCODE = '42501';
    END IF;
    PERFORM 1 FROM public.couples AS c WHERE c.id = v_couple_id AND c.status = 'active' FOR UPDATE;
    IF NOT FOUND OR NOT public.is_active_couple_member(v_couple_id) THEN
        RAISE EXCEPTION 'The active couple no longer exists.' USING ERRCODE = '42501';
    END IF;
    DELETE FROM public.couple_disconnect_approvals
    WHERE couple_id = v_couple_id AND requested_at < now() - INTERVAL '30 days';
    INSERT INTO public.couple_disconnect_approvals (couple_id, user_id)
    VALUES (v_couple_id, v_user_id)
    ON CONFLICT (couple_id, user_id) DO UPDATE SET requested_at = now();
    SELECT EXISTS (SELECT 1 FROM public.couple_disconnect_approvals AS a
        WHERE a.couple_id = v_couple_id AND a.user_id <> v_user_id AND a.requested_at >= now() - INTERVAL '30 days')
    INTO v_partner_approved;
    IF v_partner_approved THEN
        -- RLS blocks shared access immediately; Storage is removed before final database cleanup.
        UPDATE public.couples SET status = 'disconnecting' WHERE id = v_couple_id AND status = 'active';
        RETURN TRUE;
    END IF;
    RETURN FALSE;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.cancel_pair_disconnect_request() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NOT NULL THEN
        DELETE FROM public.couple_disconnect_approvals WHERE couple_id = v_couple_id AND user_id = auth.uid();
    END IF;
END;
$function$;

-- app
CREATE OR REPLACE FUNCTION public.decline_pair_disconnect_request() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.' USING ERRCODE = '42501';
    END IF;
    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NOT NULL THEN
        DELETE FROM public.couple_disconnect_approvals
        WHERE couple_id = v_couple_id AND user_id <> auth.uid() AND requested_at >= now() - INTERVAL '30 days';
    END IF;
END;
$function$;

-- service
CREATE OR REPLACE FUNCTION public.can_finalize_pair_disconnect(p_couple_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
    SELECT auth.role() = 'service_role'
       AND EXISTS (
           SELECT 1 FROM public.couples AS c
           WHERE c.id = p_couple_id AND c.status = 'disconnecting'
             AND (SELECT count(*) FROM public.couple_members AS cm WHERE cm.couple_id = c.id) = 2
       );
$function$;

-- service. Meant for a trusted cleanup worker, which does not exist yet.
CREATE OR REPLACE FUNCTION public.finalize_pair_disconnect(p_couple_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    v_member_ids UUID[];
BEGIN
    -- Only the trusted Storage cleanup worker may remove a disconnecting couple.
    IF auth.role() IS DISTINCT FROM 'service_role' THEN
        RAISE EXCEPTION 'Only the trusted cleanup worker may finalize a disconnect.' USING ERRCODE = '42501';
    END IF;
    PERFORM 1 FROM public.couples AS c WHERE c.id = p_couple_id AND c.status = 'disconnecting' FOR UPDATE;
    IF NOT FOUND THEN
        RETURN;
    END IF;
    SELECT array_agg(cm.user_id) INTO v_member_ids FROM public.couple_members AS cm WHERE cm.couple_id = p_couple_id;
    IF coalesce(cardinality(v_member_ids), 0) <> 2 THEN
        RAISE EXCEPTION 'Disconnect cleanup requires exactly two couple members.' USING ERRCODE = '23514';
    END IF;
    DELETE FROM public.pair_invites WHERE owner_id = ANY (v_member_ids);
    DELETE FROM public.couples WHERE id = p_couple_id AND status = 'disconnecting';
END;
$function$;

-- internal
CREATE OR REPLACE FUNCTION public.enqueue_partner_notification(p_couple_id uuid, p_actor_id uuid, p_kind text, p_reference_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
DECLARE
    recipient UUID;
BEGIN
    SELECT cm.user_id INTO recipient
    FROM public.couple_members AS cm
    JOIN public.couples AS c ON c.id = cm.couple_id
    WHERE cm.couple_id = p_couple_id AND cm.user_id <> p_actor_id AND c.status = 'active'
    LIMIT 1;
    IF recipient IS NOT NULL THEN
        INSERT INTO public.app_notifications (couple_id, recipient_id, actor_id, kind, reference_id)
        VALUES (p_couple_id, recipient, p_actor_id, p_kind, p_reference_id);
    END IF;
END;
$function$;

-- internal
CREATE OR REPLACE FUNCTION public.notify_partner_of_message() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
BEGIN
    PERFORM public.enqueue_partner_notification(NEW.couple_id, NEW.sender_id, 'message', NEW.id);
    RETURN NEW;
END;
$function$;

-- internal
CREATE OR REPLACE FUNCTION public.notify_partner_of_diary_entry() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp' AS $function$
BEGIN
    PERFORM public.enqueue_partner_notification(NEW.couple_id, NEW.author_id, 'diary', NEW.id);
    RETURN NEW;
END;
$function$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
    public.get_my_couple_id(), public.get_my_partner_id(), public.is_active_couple_member(uuid), public.is_my_partner(uuid),
    public.get_my_pairing_info(), public.create_pair_invite(), public.request_pairing(text), public.list_pair_requests(),
    public.approve_pair_request(uuid), public.reject_pair_request(uuid), public.mark_messages_as_read(uuid),
    public.set_message_important(uuid, boolean), public.update_my_presence(), public.clear_my_presence(),
    public.start_my_location_sharing(), public.stop_my_location_sharing(), public.update_my_location(double precision, double precision),
    public.get_pair_disconnect_status(), public.request_pair_disconnect(), public.cancel_pair_disconnect_request(),
    public.decline_pair_disconnect_request()
TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_finalize_pair_disconnect(uuid), public.finalize_pair_disconnect(uuid) TO service_role;

-- ========== TRIGGERS ==========
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
CREATE TRIGGER profiles_set_updated_at BEFORE INSERT OR UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER couples_set_updated_at BEFORE INSERT OR UPDATE ON public.couples FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER memories_set_updated_at BEFORE INSERT OR UPDATE ON public.memories FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER pair_requests_set_updated_at BEFORE UPDATE ON public.pair_requests FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER shared_diary_entries_set_updated_at BEFORE UPDATE ON public.shared_diary_entries FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER couple_members_enforce_two BEFORE INSERT ON public.couple_members FOR EACH ROW EXECUTE FUNCTION public.enforce_two_active_couple_members();
CREATE TRIGGER messages_notify_partner AFTER INSERT ON public.messages FOR EACH ROW EXECUTE FUNCTION public.notify_partner_of_message();
CREATE TRIGGER shared_diary_entries_notify_partner AFTER INSERT ON public.shared_diary_entries FOR EACH ROW EXECUTE FUNCTION public.notify_partner_of_diary_entry();

-- ========== POLICIES, public (all PERMISSIVE, TO authenticated) ==========
CREATE POLICY profiles_select_self_or_partner ON public.profiles FOR SELECT TO authenticated USING (id = auth.uid() OR public.is_my_partner(id));
CREATE POLICY profiles_insert_self ON public.profiles FOR INSERT TO authenticated WITH CHECK (id = auth.uid());
CREATE POLICY profiles_update_self ON public.profiles FOR UPDATE TO authenticated USING (id = auth.uid()) WITH CHECK (id = auth.uid());
CREATE POLICY couples_select_active_member ON public.couples FOR SELECT TO authenticated USING (status = 'active' AND id = public.get_my_couple_id());
CREATE POLICY couple_members_select_self_or_partner ON public.couple_members FOR SELECT TO authenticated USING (user_id = auth.uid() OR (couple_id = public.get_my_couple_id() AND user_id <> auth.uid()));
CREATE POLICY pair_requests_select_sender_or_receiver ON public.pair_requests FOR SELECT TO authenticated USING (sender_id = auth.uid() OR receiver_id = auth.uid());
CREATE POLICY messages_select_active_couple ON public.messages FOR SELECT TO authenticated USING (couple_id = public.get_my_couple_id());
CREATE POLICY messages_insert_as_sender ON public.messages FOR INSERT TO authenticated WITH CHECK (
    sender_id = auth.uid() AND couple_id = public.get_my_couple_id() AND is_read = false AND read_at IS NULL
    AND ((media_type = 'text' AND media_url IS NULL)
      OR (media_type = ANY (ARRAY['image', 'video']) AND media_url ~ ('^' || couple_id::text || '/' || sender_id::text || '_[0-9]+\.[A-Za-z0-9]{1,10}$'))));
CREATE POLICY messages_delete_own ON public.messages FOR DELETE TO authenticated USING (sender_id = auth.uid() AND couple_id = public.get_my_couple_id());
CREATE POLICY memories_select_active_couple ON public.memories FOR SELECT TO authenticated USING (couple_id = public.get_my_couple_id());
CREATE POLICY memories_insert_as_member ON public.memories FOR INSERT TO authenticated WITH CHECK (
    user_id = auth.uid() AND couple_id = public.get_my_couple_id()
    AND image_url ~ ('^' || couple_id::text || '/' || user_id::text || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$'));
CREATE POLICY memories_update_favorite_as_member ON public.memories FOR UPDATE TO authenticated USING (couple_id = public.get_my_couple_id()) WITH CHECK (couple_id = public.get_my_couple_id());
CREATE POLICY memories_delete_as_member ON public.memories FOR DELETE TO authenticated USING (couple_id = public.get_my_couple_id());
CREATE POLICY shared_diary_entries_select_active_couple ON public.shared_diary_entries FOR SELECT TO authenticated USING (couple_id = public.get_my_couple_id());
CREATE POLICY shared_diary_entries_insert_as_author ON public.shared_diary_entries FOR INSERT TO authenticated WITH CHECK (author_id = auth.uid() AND couple_id = public.get_my_couple_id());
CREATE POLICY shared_diary_entries_update_as_author ON public.shared_diary_entries FOR UPDATE TO authenticated USING (author_id = auth.uid() AND couple_id = public.get_my_couple_id()) WITH CHECK (author_id = auth.uid() AND couple_id = public.get_my_couple_id());
CREATE POLICY shared_diary_entries_delete_as_author ON public.shared_diary_entries FOR DELETE TO authenticated USING (author_id = auth.uid() AND couple_id = public.get_my_couple_id());
CREATE POLICY shared_locations_select_active_couple ON public.shared_locations FOR SELECT TO authenticated USING (couple_id = public.get_my_couple_id() AND sharing_expires_at > now());
CREATE POLICY couple_presence_select_active_couple ON public.couple_presence FOR SELECT TO authenticated USING (couple_id = public.get_my_couple_id());
CREATE POLICY app_notifications_select_recipient ON public.app_notifications FOR SELECT TO authenticated USING (recipient_id = auth.uid() AND couple_id = public.get_my_couple_id());
CREATE POLICY app_notifications_mark_read ON public.app_notifications FOR UPDATE TO authenticated USING (recipient_id = auth.uid() AND couple_id = public.get_my_couple_id()) WITH CHECK (recipient_id = auth.uid() AND couple_id = public.get_my_couple_id() AND read_at IS NOT NULL);

-- ========== STORAGE ==========
-- Every bucket is private. File names carry the owner's id, so the rules below
-- can tell who uploaded a file.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types) VALUES
    ('avatars', 'avatars', FALSE, 5242880,
     ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp']),
    ('chat-attachments', 'chat-attachments', FALSE, 20971520,
     ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp', 'image/heic', 'image/heif', 'image/gif',
           'video/mp4', 'video/quicktime', 'video/webm', 'video/mov', 'video/3gp', 'video/3gpp', 'video/m4v', 'video/x-m4v']),
    ('memories', 'memories', FALSE, 10485760,
     ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp', 'image/heic', 'image/heif', 'image/gif'])
ON CONFLICT (id) DO NOTHING;

CREATE POLICY avatars_select_self_or_partner ON storage.objects FOR SELECT TO authenticated USING (
    bucket_id = 'avatars' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] IN (auth.uid()::text, public.get_my_partner_id()::text));

CREATE POLICY avatars_insert_own_path ON storage.objects FOR INSERT TO authenticated WITH CHECK (
    bucket_id = 'avatars' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = auth.uid()::text
    AND storage.filename(name) ~ '^avatar_[0-9]+\.(jpg|jpeg|png|webp)$');

CREATE POLICY avatars_update_own_path ON storage.objects FOR UPDATE TO authenticated USING (
    bucket_id = 'avatars' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = auth.uid()::text) WITH CHECK (
    bucket_id = 'avatars' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = auth.uid()::text
    AND storage.filename(name) ~ '^avatar_[0-9]+\.(jpg|jpeg|png|webp)$');

CREATE POLICY avatars_delete_own_path ON storage.objects FOR DELETE TO authenticated USING (
    bucket_id = 'avatars' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = auth.uid()::text);

CREATE POLICY chat_attachments_select_couple ON storage.objects FOR SELECT TO authenticated USING (
    bucket_id = 'chat-attachments' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text);

CREATE POLICY chat_attachments_insert_own_path ON storage.objects FOR INSERT TO authenticated WITH CHECK (
    bucket_id = 'chat-attachments' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text
    AND storage.filename(name) ~ ('^' || auth.uid()::text || '_[0-9]+\.[A-Za-z0-9]{1,10}$'));

CREATE POLICY chat_attachments_delete_own_path ON storage.objects FOR DELETE TO authenticated USING (
    bucket_id = 'chat-attachments' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text
    AND storage.filename(name) ~ ('^' || auth.uid()::text || '_[0-9]+\.[A-Za-z0-9]{1,10}$'));

CREATE POLICY memories_storage_select_couple ON storage.objects FOR SELECT TO authenticated USING (
    bucket_id = 'memories' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text);

CREATE POLICY memories_storage_insert_own_path ON storage.objects FOR INSERT TO authenticated WITH CHECK (
    bucket_id = 'memories' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text
    AND storage.filename(name) ~ ('^' || auth.uid()::text || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$'));

CREATE POLICY memories_storage_update_own_path ON storage.objects FOR UPDATE TO authenticated USING (
    bucket_id = 'memories' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text
    AND storage.filename(name) ~ ('^' || auth.uid()::text || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$')) WITH CHECK (
    bucket_id = 'memories' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text
    AND storage.filename(name) ~ ('^' || auth.uid()::text || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$'));

CREATE POLICY memories_storage_delete_couple ON storage.objects FOR DELETE TO authenticated USING (
    bucket_id = 'memories' AND cardinality(storage.foldername(name)) = 1
    AND (storage.foldername(name))[1] = public.get_my_couple_id()::text);
