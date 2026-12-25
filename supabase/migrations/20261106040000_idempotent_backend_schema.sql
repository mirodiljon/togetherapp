CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

REVOKE CREATE ON SCHEMA public FROM PUBLIC, anon, authenticated;
REVOKE CREATE ON SCHEMA extensions FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    display_name TEXT NOT NULL DEFAULT '' CHECK (length(display_name) <= 120),
    bio TEXT CHECK (bio IS NULL OR length(bio) <= 2000),
    phone_number TEXT CHECK (phone_number IS NULL OR length(phone_number) <= 40),
    emoji_status TEXT CHECK (emoji_status IS NULL OR length(emoji_status) <= 64),
    avatar_path TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.couples (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'disconnecting')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.couple_members (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    joined_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS couple_members_couple_id_idx ON public.couple_members (couple_id);

CREATE TABLE IF NOT EXISTS public.pair_invites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    code TEXT NOT NULL UNIQUE CHECK (code ~ '^[A-HJ-NP-Z2-9]{6}$'),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ,
    CONSTRAINT pair_invites_expiration_after_creation CHECK (expires_at > created_at)
);

CREATE INDEX IF NOT EXISTS pair_invites_owner_expiration_idx
    ON public.pair_invites (owner_id, expires_at DESC);

CREATE TABLE IF NOT EXISTS public.pair_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invite_id UUID NOT NULL REFERENCES public.pair_invites(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    receiver_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'rejected')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT pair_requests_not_self CHECK (sender_id <> receiver_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS pair_requests_one_pending_per_sender_idx
    ON public.pair_requests (sender_id)
    WHERE status = 'pending';

CREATE INDEX IF NOT EXISTS pair_requests_receiver_status_created_idx
    ON public.pair_requests (receiver_id, status, created_at DESC);

CREATE TABLE IF NOT EXISTS public.messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    content TEXT CHECK (content IS NULL OR length(content) <= 20000),
    media_url TEXT,
    media_type TEXT NOT NULL DEFAULT 'text'
        CHECK (media_type IN ('text', 'image', 'video')),
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT messages_media_type_consistency CHECK (
        (media_type = 'text' AND media_url IS NULL)
        OR (media_type IN ('image', 'video') AND media_url IS NOT NULL)
    ),
    CONSTRAINT messages_have_content_or_media CHECK (
        NULLIF(btrim(content), '') IS NOT NULL OR media_url IS NOT NULL
    ),
    CONSTRAINT messages_read_receipt_consistency CHECK (
        (NOT is_read AND read_at IS NULL) OR (is_read AND read_at IS NOT NULL)
    )
);

CREATE INDEX IF NOT EXISTS messages_couple_created_idx
    ON public.messages (couple_id, created_at);

CREATE TABLE IF NOT EXISTS public.memories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    image_url TEXT NOT NULL,
    caption TEXT CHECK (caption IS NULL OR length(caption) <= 2000),
    memory_date TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_favorite BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT memories_storage_path_format CHECK (
        image_url ~ '^[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}_[0-9]+\.[A-Za-z0-9]{1,10}$'
    )
);

CREATE INDEX IF NOT EXISTS memories_couple_date_idx
    ON public.memories (couple_id, memory_date DESC, created_at DESC);

ALTER TABLE public.messages
    ADD COLUMN IF NOT EXISTS is_important BOOLEAN NOT NULL DEFAULT FALSE;

CREATE INDEX IF NOT EXISTS messages_important_couple_idx
    ON public.messages (couple_id, created_at DESC)
    WHERE is_important;

CREATE TABLE IF NOT EXISTS public.shared_diary_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    author_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL DEFAULT '' CHECK (length(title) <= 160),
    body TEXT NOT NULL CHECK (length(body) <= 12000 AND length(btrim(body)) > 0),
    entry_date DATE NOT NULL DEFAULT CURRENT_DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS shared_diary_entries_couple_date_idx
    ON public.shared_diary_entries (couple_id, entry_date DESC, created_at DESC);

CREATE TABLE IF NOT EXISTS public.shared_locations (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT shared_locations_coordinate_pair CHECK (
        (latitude IS NULL AND longitude IS NULL)
        OR (
            latitude IS NOT NULL
            AND longitude IS NOT NULL
            AND latitude BETWEEN -90 AND 90
            AND longitude BETWEEN -180 AND 180
        )
    )
);

CREATE INDEX IF NOT EXISTS shared_locations_couple_id_idx ON public.shared_locations (couple_id);

CREATE TABLE IF NOT EXISTS public.couple_presence (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS couple_presence_couple_id_idx ON public.couple_presence (couple_id);

CREATE TABLE IF NOT EXISTS public.app_notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    recipient_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    actor_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('message', 'diary')),
    reference_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    read_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS app_notifications_recipient_unread_idx
    ON public.app_notifications (recipient_id, created_at DESC)
    WHERE read_at IS NULL;

CREATE TABLE IF NOT EXISTS public.couple_disconnect_approvals (
    couple_id UUID NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    requested_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (couple_id, user_id)
);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couples ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couple_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pair_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pair_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.memories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shared_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shared_diary_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couple_presence ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.couple_disconnect_approvals ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.get_my_couple_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
    -- SECURITY DEFINER avoids recursive evaluation of couple_members RLS.
    SELECT cm.couple_id
    FROM public.couple_members AS cm
    JOIN public.couples AS c ON c.id = cm.couple_id
    WHERE cm.user_id = auth.uid()
      AND c.status = 'active'
    LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.get_my_partner_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
    SELECT partner.user_id
    FROM public.couple_members AS mine
    JOIN public.couples AS c
      ON c.id = mine.couple_id
     AND c.status = 'active'
    JOIN public.couple_members AS partner
      ON partner.couple_id = mine.couple_id
     AND partner.user_id <> mine.user_id
    WHERE mine.user_id = auth.uid()
    LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_my_partner(p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.couple_members AS mine
        JOIN public.couples AS c
          ON c.id = mine.couple_id
         AND c.status = 'active'
        JOIN public.couple_members AS partner
          ON partner.couple_id = mine.couple_id
        WHERE mine.user_id = auth.uid()
          AND partner.user_id = p_user_id
          AND partner.user_id <> mine.user_id
    );
$$;

CREATE OR REPLACE FUNCTION public.is_active_couple_member(p_couple_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.couple_members AS cm
        JOIN public.couples AS c
          ON c.id = cm.couple_id
         AND c.status = 'active'
        WHERE cm.couple_id = p_couple_id
          AND cm.user_id = auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS profiles_set_updated_at ON public.profiles;
CREATE TRIGGER profiles_set_updated_at
    BEFORE INSERT OR UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS couples_set_updated_at ON public.couples;
CREATE TRIGGER couples_set_updated_at
    BEFORE INSERT OR UPDATE ON public.couples
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS pair_requests_set_updated_at ON public.pair_requests;
CREATE TRIGGER pair_requests_set_updated_at
    BEFORE UPDATE ON public.pair_requests
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS memories_set_updated_at ON public.memories;
CREATE TRIGGER memories_set_updated_at
    BEFORE INSERT OR UPDATE ON public.memories
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.enforce_two_active_couple_members()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
    v_member_count INTEGER;
BEGIN
    -- Locking the couple row serializes inserts so concurrent joins cannot add a third member.
    PERFORM 1
    FROM public.couples AS c
    WHERE c.id = NEW.couple_id
      AND c.status = 'active'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'The couple is not active.'
            USING ERRCODE = '23514';
    END IF;

    SELECT count(*) INTO v_member_count
    FROM public.couple_members AS cm
    WHERE cm.couple_id = NEW.couple_id;

    IF v_member_count >= 2 THEN
        RAISE EXCEPTION 'A couple cannot have more than two members.'
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS couple_members_enforce_two ON public.couple_members;
CREATE TRIGGER couple_members_enforce_two
    BEFORE INSERT ON public.couple_members
    FOR EACH ROW EXECUTE FUNCTION public.enforce_two_active_couple_members();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.profiles (id, display_name)
    VALUES (
        NEW.id,
        coalesce(NEW.raw_user_meta_data ->> 'display_name', '')
    )
    ON CONFLICT (id) DO NOTHING;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

DROP POLICY IF EXISTS profiles_select_self_or_partner ON public.profiles;
CREATE POLICY profiles_select_self_or_partner
    ON public.profiles
    FOR SELECT TO authenticated
    USING (id = auth.uid() OR public.is_my_partner(id));

DROP POLICY IF EXISTS profiles_insert_self ON public.profiles;
CREATE POLICY profiles_insert_self
    ON public.profiles
    FOR INSERT TO authenticated
    WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS profiles_update_self ON public.profiles;
CREATE POLICY profiles_update_self
    ON public.profiles
    FOR UPDATE TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS couples_select_active_member ON public.couples;
CREATE POLICY couples_select_active_member
    ON public.couples
    FOR SELECT TO authenticated
    USING (status = 'active' AND id = public.get_my_couple_id());

DROP POLICY IF EXISTS couple_members_select_self_or_partner ON public.couple_members;
CREATE POLICY couple_members_select_self_or_partner
    ON public.couple_members
    FOR SELECT TO authenticated
    USING (
        user_id = auth.uid()
        OR (couple_id = public.get_my_couple_id() AND user_id <> auth.uid())
    );

DROP POLICY IF EXISTS pair_requests_select_sender_or_receiver ON public.pair_requests;
CREATE POLICY pair_requests_select_sender_or_receiver
    ON public.pair_requests
    FOR SELECT TO authenticated
    USING (sender_id = auth.uid() OR receiver_id = auth.uid());

DROP POLICY IF EXISTS messages_select_active_couple ON public.messages;
CREATE POLICY messages_select_active_couple
    ON public.messages
    FOR SELECT TO authenticated
    USING (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS messages_insert_as_sender ON public.messages;
CREATE POLICY messages_insert_as_sender
    ON public.messages
    FOR INSERT TO authenticated
    WITH CHECK (
        sender_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
        AND is_read = FALSE
        AND read_at IS NULL
        AND (
            (media_type = 'text' AND media_url IS NULL)
            OR (
                media_type IN ('image', 'video')
                AND media_url ~ (
                    '^' || couple_id::TEXT || '/'
                    || sender_id::TEXT || '_[0-9]+\.[A-Za-z0-9]{1,10}$'
                )
            )
        )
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

DROP POLICY IF EXISTS memories_select_active_couple ON public.memories;
CREATE POLICY memories_select_active_couple
    ON public.memories
    FOR SELECT TO authenticated
    USING (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS memories_insert_as_member ON public.memories;
CREATE POLICY memories_insert_as_member
    ON public.memories
    FOR INSERT TO authenticated
    WITH CHECK (
        user_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
        AND image_url ~ (
            '^' || couple_id::TEXT || '/'
            || user_id::TEXT || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$'
        )
    );

DROP POLICY IF EXISTS memories_update_favorite_as_member ON public.memories;
CREATE POLICY memories_update_favorite_as_member
    ON public.memories
    FOR UPDATE TO authenticated
    USING (couple_id = public.get_my_couple_id())
    WITH CHECK (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS memories_delete_as_member ON public.memories;
CREATE POLICY memories_delete_as_member
    ON public.memories
    FOR DELETE TO authenticated
    USING (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS shared_locations_select_active_couple ON public.shared_locations;
CREATE POLICY shared_locations_select_active_couple
    ON public.shared_locations
    FOR SELECT TO authenticated
    USING (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS shared_diary_entries_select_active_couple ON public.shared_diary_entries;
CREATE POLICY shared_diary_entries_select_active_couple
    ON public.shared_diary_entries
    FOR SELECT TO authenticated
    USING (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS shared_diary_entries_insert_as_author ON public.shared_diary_entries;
CREATE POLICY shared_diary_entries_insert_as_author
    ON public.shared_diary_entries
    FOR INSERT TO authenticated
    WITH CHECK (
        author_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    );

DROP POLICY IF EXISTS shared_diary_entries_update_as_author ON public.shared_diary_entries;
CREATE POLICY shared_diary_entries_update_as_author
    ON public.shared_diary_entries
    FOR UPDATE TO authenticated
    USING (
        author_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    )
    WITH CHECK (
        author_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    );

DROP POLICY IF EXISTS shared_diary_entries_delete_as_author ON public.shared_diary_entries;
CREATE POLICY shared_diary_entries_delete_as_author
    ON public.shared_diary_entries
    FOR DELETE TO authenticated
    USING (
        author_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
    );

DROP POLICY IF EXISTS couple_presence_select_active_couple ON public.couple_presence;
CREATE POLICY couple_presence_select_active_couple
    ON public.couple_presence
    FOR SELECT TO authenticated
    USING (couple_id = public.get_my_couple_id());

DROP POLICY IF EXISTS app_notifications_select_recipient ON public.app_notifications;
CREATE POLICY app_notifications_select_recipient
    ON public.app_notifications
    FOR SELECT TO authenticated
    USING (
        recipient_id = auth.uid()
        AND couple_id = public.get_my_couple_id()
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

REVOKE ALL ON TABLE public.profiles,
    public.couples,
    public.couple_members,
    public.pair_invites,
    public.pair_requests,
    public.messages,
    public.memories,
    public.shared_locations,
    public.shared_diary_entries,
    public.couple_presence,
    public.app_notifications,
    public.couple_disconnect_approvals
FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE public.profiles,
    public.couples,
    public.couple_members,
    public.pair_requests
TO authenticated;

GRANT INSERT (id, display_name, bio, phone_number, emoji_status, avatar_path, updated_at)
    ON public.profiles TO authenticated;
GRANT UPDATE (display_name, bio, phone_number, emoji_status, avatar_path, updated_at)
    ON public.profiles TO authenticated;

GRANT SELECT, INSERT, DELETE ON TABLE public.messages TO authenticated;
GRANT SELECT, INSERT, DELETE ON TABLE public.memories TO authenticated;
GRANT UPDATE (is_favorite) ON TABLE public.memories TO authenticated;
GRANT SELECT ON TABLE public.shared_locations TO authenticated;
GRANT SELECT, INSERT, DELETE ON TABLE public.shared_diary_entries TO authenticated;
GRANT UPDATE (title, body, entry_date, updated_at)
    ON TABLE public.shared_diary_entries TO authenticated;
GRANT SELECT ON TABLE public.couple_presence TO authenticated;
GRANT SELECT ON TABLE public.app_notifications TO authenticated;
GRANT UPDATE (read_at) ON TABLE public.app_notifications TO authenticated;

DROP FUNCTION IF EXISTS public.get_my_pairing_info();
CREATE OR REPLACE FUNCTION public.get_my_pairing_info()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
    v_partner_id UUID;
    v_partner_profile JSONB;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RETURN jsonb_build_object('is_paired', FALSE);
    END IF;

    SELECT cm.user_id INTO v_partner_id
    FROM public.couple_members AS cm
    WHERE cm.couple_id = v_couple_id
      AND cm.user_id <> auth.uid()
    LIMIT 1;

    IF v_partner_id IS NOT NULL THEN
        SELECT jsonb_build_object(
            'id', p.id,
            'display_name', p.display_name,
            'bio', p.bio,
            'emoji_status', p.emoji_status,
            'avatar_path', p.avatar_path
        )
        INTO v_partner_profile
        FROM public.profiles AS p
        WHERE p.id = v_partner_id;
    END IF;

    RETURN jsonb_build_object(
        'is_paired', v_partner_id IS NOT NULL,
        'couple_id', v_couple_id,
        'partner_id', v_partner_id,
        'partner_profile', v_partner_profile
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.create_pair_invite()
RETURNS TABLE (code TEXT, expires_at TIMESTAMPTZ)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_random BYTEA;
    v_code TEXT;
    v_expires_at TIMESTAMPTZ := now() + INTERVAL '10 minutes';
    v_index INTEGER;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    PERFORM pg_advisory_xact_lock(
        pg_catalog.hashtextextended(v_user_id::TEXT, 0)
    );

    IF EXISTS (
        SELECT 1 FROM public.couple_members WHERE user_id = v_user_id
    ) THEN
        RAISE EXCEPTION 'You are already paired.'
            USING ERRCODE = '23514';
    END IF;

    UPDATE public.pair_invites
    SET used_at = coalesce(used_at, now())
    WHERE owner_id = v_user_id
      AND used_at IS NULL;

    UPDATE public.pair_requests
    SET status = 'rejected'
    WHERE receiver_id = v_user_id
      AND status = 'pending';

    LOOP
        v_random := extensions.gen_random_bytes(6);
        v_code := '';
        FOR v_index IN 0..5 LOOP
            v_code := v_code || pg_catalog.substr(
                'ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
                (pg_catalog.get_byte(v_random, v_index) & 31) + 1,
                1
            );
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
$$;

CREATE OR REPLACE FUNCTION public.request_pairing(p_code TEXT)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_invite public.pair_invites%ROWTYPE;
    v_request_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    IF p_code IS NULL OR length(btrim(p_code)) <> 6
       OR upper(btrim(p_code)) !~ '^[A-HJ-NP-Z2-9]{6}$' THEN
        RAISE EXCEPTION 'The invitation code is invalid or expired.'
            USING ERRCODE = '22023';
    END IF;

    PERFORM pg_advisory_xact_lock(
        pg_catalog.hashtextextended(v_user_id::TEXT, 0)
    );

    IF EXISTS (
        SELECT 1 FROM public.couple_members WHERE user_id = v_user_id
    ) THEN
        RAISE EXCEPTION 'You are already paired.'
            USING ERRCODE = '23514';
    END IF;

    SELECT pi.* INTO v_invite
    FROM public.pair_invites AS pi
    WHERE pi.code = upper(btrim(p_code))
      AND pi.used_at IS NULL
      AND pi.expires_at > now()
    FOR UPDATE;

    IF NOT FOUND OR v_invite.owner_id = v_user_id THEN
        RAISE EXCEPTION 'The invitation code is invalid or expired.'
            USING ERRCODE = '22023';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.couple_members WHERE user_id = v_invite.owner_id
    ) THEN
        RAISE EXCEPTION 'The invitation owner is already paired.'
            USING ERRCODE = '23514';
    END IF;

    SELECT pr.id INTO v_request_id
    FROM public.pair_requests AS pr
    WHERE pr.sender_id = v_user_id
      AND pr.receiver_id = v_invite.owner_id
      AND pr.status = 'pending';

    IF v_request_id IS NOT NULL THEN
        RETURN v_request_id;
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.pair_requests AS pr
        WHERE pr.sender_id = v_user_id
          AND pr.status = 'pending'
    ) THEN
        RAISE EXCEPTION 'You already have a pending pairing request.'
            USING ERRCODE = '23505';
    END IF;

    INSERT INTO public.pair_requests (invite_id, sender_id, receiver_id)
    VALUES (v_invite.id, v_user_id, v_invite.owner_id)
    RETURNING id INTO v_request_id;

    RETURN v_request_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.list_pair_requests()
RETURNS TABLE (
    request_id UUID,
    requester_id UUID,
    requester_name TEXT,
    created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
    SELECT pr.id,
           pr.sender_id,
           coalesce(p.display_name, 'Together user'),
           pr.created_at
    FROM public.pair_requests AS pr
    LEFT JOIN public.profiles AS p ON p.id = pr.sender_id
    WHERE pr.receiver_id = auth.uid()
      AND pr.status = 'pending'
    ORDER BY pr.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.approve_pair_request(p_request_id UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_request public.pair_requests%ROWTYPE;
    v_invite public.pair_invites%ROWTYPE;
    v_couple_id UUID;
    v_first_lock TEXT;
    v_second_lock TEXT;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    SELECT pr.* INTO v_request
    FROM public.pair_requests AS pr
    WHERE pr.id = p_request_id
    FOR UPDATE;

    IF NOT FOUND OR v_request.receiver_id <> v_user_id
       OR v_request.status <> 'pending' THEN
        RAISE EXCEPTION 'The pairing request is unavailable.'
            USING ERRCODE = '42501';
    END IF;

    v_first_lock := least(v_user_id::TEXT, v_request.sender_id::TEXT);
    v_second_lock := greatest(v_user_id::TEXT, v_request.sender_id::TEXT);
    PERFORM pg_advisory_xact_lock(pg_catalog.hashtextextended(v_first_lock, 0));
    PERFORM pg_advisory_xact_lock(pg_catalog.hashtextextended(v_second_lock, 0));

    SELECT pi.* INTO v_invite
    FROM public.pair_invites AS pi
    WHERE pi.id = v_request.invite_id
    FOR UPDATE;

    IF NOT FOUND OR v_invite.owner_id <> v_user_id
       OR v_invite.used_at IS NOT NULL
       OR v_invite.expires_at <= now() THEN
        RAISE EXCEPTION 'The invitation code is invalid or expired.'
            USING ERRCODE = '23514';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.couple_members
        WHERE user_id IN (v_user_id, v_request.sender_id)
    ) THEN
        RAISE EXCEPTION 'One of the users is already paired.'
            USING ERRCODE = '23514';
    END IF;

    INSERT INTO public.couples DEFAULT VALUES
    RETURNING id INTO v_couple_id;

    INSERT INTO public.couple_members (user_id, couple_id)
    VALUES (v_user_id, v_couple_id), (v_request.sender_id, v_couple_id);

    UPDATE public.pair_invites
    SET used_at = now()
    WHERE owner_id IN (v_user_id, v_request.sender_id)
      AND used_at IS NULL;

    UPDATE public.pair_requests
    SET status = CASE WHEN id = v_request.id THEN 'approved' ELSE 'rejected' END
    WHERE status = 'pending'
      AND id <> v_request.id
      AND (
          sender_id IN (v_user_id, v_request.sender_id)
          OR receiver_id IN (v_user_id, v_request.sender_id)
      );

    UPDATE public.pair_requests
    SET status = 'approved'
    WHERE id = v_request.id;

    RETURN v_couple_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_pair_request(p_request_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_updated BOOLEAN;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    UPDATE public.pair_requests
    SET status = 'rejected'
    WHERE id = p_request_id
      AND receiver_id = auth.uid()
      AND status = 'pending';

    v_updated := FOUND;
    RETURN v_updated;
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_messages_as_read(p_couple_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL OR p_couple_id IS DISTINCT FROM v_couple_id THEN
        RAISE EXCEPTION 'You are not a member of this active couple.'
            USING ERRCODE = '42501';
    END IF;

    UPDATE public.messages
    SET is_read = TRUE,
        read_at = now()
    WHERE couple_id = v_couple_id
      AND sender_id <> v_user_id
      AND NOT is_read;
END;
$$;

CREATE OR REPLACE FUNCTION public.start_my_location_sharing()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.'
            USING ERRCODE = '42501';
    END IF;

    INSERT INTO public.shared_locations (user_id, couple_id, updated_at)
    VALUES (v_user_id, v_couple_id, now())
    ON CONFLICT (user_id)
    DO UPDATE SET
        couple_id = EXCLUDED.couple_id,
        latitude = NULL,
        longitude = NULL,
        updated_at = now();
END;
$$;

CREATE OR REPLACE FUNCTION public.update_my_location(
    p_latitude DOUBLE PRECISION,
    p_longitude DOUBLE PRECISION
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    IF p_latitude IS NULL OR p_latitude NOT BETWEEN -90 AND 90
       OR p_longitude IS NULL OR p_longitude NOT BETWEEN -180 AND 180 THEN
        RAISE EXCEPTION 'Coordinates are outside the valid range.'
            USING ERRCODE = '22023';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.'
            USING ERRCODE = '42501';
    END IF;

    UPDATE public.shared_locations
    SET latitude = p_latitude,
        longitude = p_longitude,
        updated_at = now()
    WHERE user_id = auth.uid()
      AND couple_id = v_couple_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Location sharing has not been enabled.'
            USING ERRCODE = '42501';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.stop_my_location_sharing()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    DELETE FROM public.shared_locations
    WHERE user_id = auth.uid();
END;
$$;

CREATE OR REPLACE FUNCTION public.get_pair_disconnect_status()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RETURN jsonb_build_object(
            'requested_by_me', FALSE,
            'requested_by_partner', FALSE
        );
    END IF;

    RETURN jsonb_build_object(
        'requested_by_me',
        EXISTS (
            SELECT 1
            FROM public.couple_disconnect_approvals AS a
            WHERE a.couple_id = v_couple_id
              AND a.user_id = v_user_id
              AND a.requested_at >= now() - INTERVAL '30 days'
        ),
        'requested_by_partner',
        EXISTS (
            SELECT 1
            FROM public.couple_disconnect_approvals AS a
            WHERE a.couple_id = v_couple_id
              AND a.user_id <> v_user_id
              AND a.requested_at >= now() - INTERVAL '30 days'
        )
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.request_pair_disconnect()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_couple_id UUID;
    v_partner_approved BOOLEAN;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NULL THEN
        RAISE EXCEPTION 'An active couple is required.'
            USING ERRCODE = '42501';
    END IF;

    PERFORM 1
    FROM public.couples AS c
    WHERE c.id = v_couple_id
      AND c.status = 'active'
    FOR UPDATE;

    IF NOT FOUND OR NOT public.is_active_couple_member(v_couple_id) THEN
        RAISE EXCEPTION 'The active couple no longer exists.'
            USING ERRCODE = '42501';
    END IF;

    DELETE FROM public.couple_disconnect_approvals
    WHERE couple_id = v_couple_id
      AND requested_at < now() - INTERVAL '30 days';

    INSERT INTO public.couple_disconnect_approvals (couple_id, user_id)
    VALUES (v_couple_id, v_user_id)
    ON CONFLICT (couple_id, user_id)
    DO UPDATE SET requested_at = now();

    SELECT EXISTS (
        SELECT 1
        FROM public.couple_disconnect_approvals AS a
        WHERE a.couple_id = v_couple_id
          AND a.user_id <> v_user_id
          AND a.requested_at >= now() - INTERVAL '30 days'
    )
    INTO v_partner_approved;

    IF v_partner_approved THEN
        -- RLS blocks shared access immediately; Storage is removed before final database cleanup.
        UPDATE public.couples
        SET status = 'disconnecting'
        WHERE id = v_couple_id
          AND status = 'active';
        RETURN TRUE;
    END IF;

    RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_pair_disconnect_request()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NOT NULL THEN
        DELETE FROM public.couple_disconnect_approvals
        WHERE couple_id = v_couple_id
          AND user_id = auth.uid();
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.decline_pair_disconnect_request()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_couple_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication is required.'
            USING ERRCODE = '42501';
    END IF;

    v_couple_id := public.get_my_couple_id();
    IF v_couple_id IS NOT NULL THEN
        DELETE FROM public.couple_disconnect_approvals
        WHERE couple_id = v_couple_id
          AND user_id <> auth.uid()
          AND requested_at >= now() - INTERVAL '30 days';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.finalize_pair_disconnect(p_couple_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    v_member_ids UUID[];
BEGIN
    -- Only the trusted Storage cleanup worker may remove a disconnecting couple.
    IF auth.role() IS DISTINCT FROM 'service_role' THEN
        RAISE EXCEPTION 'Only the trusted cleanup worker may finalize a disconnect.'
            USING ERRCODE = '42501';
    END IF;

    PERFORM 1
    FROM public.couples AS c
    WHERE c.id = p_couple_id
      AND c.status = 'disconnecting'
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN;
    END IF;

    SELECT array_agg(cm.user_id) INTO v_member_ids
    FROM public.couple_members AS cm
    WHERE cm.couple_id = p_couple_id;

    IF coalesce(cardinality(v_member_ids), 0) <> 2 THEN
        RAISE EXCEPTION 'Disconnect cleanup requires exactly two couple members.'
            USING ERRCODE = '23514';
    END IF;

    DELETE FROM public.pair_invites
    WHERE owner_id = ANY (v_member_ids);

    DELETE FROM public.couples
    WHERE id = p_couple_id
      AND status = 'disconnecting';
END;
$$;

CREATE OR REPLACE FUNCTION public.can_finalize_pair_disconnect(p_couple_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
    SELECT auth.role() = 'service_role'
       AND EXISTS (
           SELECT 1
           FROM public.couples AS c
           WHERE c.id = p_couple_id
             AND c.status = 'disconnecting'
             AND (
                 SELECT count(*)
                 FROM public.couple_members AS cm
                 WHERE cm.couple_id = c.id
             ) = 2
       );
$$;

CREATE OR REPLACE FUNCTION public.enqueue_partner_notification(
    p_couple_id UUID,
    p_actor_id UUID,
    p_kind TEXT,
    p_reference_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    recipient UUID;
BEGIN
    SELECT cm.user_id
    INTO recipient
    FROM public.couple_members AS cm
    JOIN public.couples AS c ON c.id = cm.couple_id
    WHERE cm.couple_id = p_couple_id
      AND cm.user_id <> p_actor_id
      AND c.status = 'active'
    LIMIT 1;

    IF recipient IS NOT NULL THEN
        INSERT INTO public.app_notifications (
            couple_id, recipient_id, actor_id, kind, reference_id
        )
        VALUES (p_couple_id, recipient, p_actor_id, p_kind, p_reference_id);
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_partner_of_message()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
BEGIN
    PERFORM public.enqueue_partner_notification(
        NEW.couple_id, NEW.sender_id, 'message', NEW.id
    );
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.notify_partner_of_diary_entry()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
BEGIN
    PERFORM public.enqueue_partner_notification(
        NEW.couple_id, NEW.author_id, 'diary', NEW.id
    );
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS shared_diary_entries_set_updated_at ON public.shared_diary_entries;
CREATE TRIGGER shared_diary_entries_set_updated_at
    BEFORE UPDATE ON public.shared_diary_entries
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS messages_notify_partner ON public.messages;
CREATE TRIGGER messages_notify_partner
    AFTER INSERT ON public.messages
    FOR EACH ROW EXECUTE FUNCTION public.notify_partner_of_message();

DROP TRIGGER IF EXISTS shared_diary_entries_notify_partner ON public.shared_diary_entries;
CREATE TRIGGER shared_diary_entries_notify_partner
    AFTER INSERT ON public.shared_diary_entries
    FOR EACH ROW EXECUTE FUNCTION public.notify_partner_of_diary_entry();

CREATE OR REPLACE FUNCTION public.update_my_presence()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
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
    SET couple_id = EXCLUDED.couple_id,
        last_seen_at = EXCLUDED.last_seen_at;
END;
$$;

CREATE OR REPLACE FUNCTION public.clear_my_presence()
RETURNS VOID
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
    DELETE FROM public.couple_presence
    WHERE user_id = auth.uid();
$$;

CREATE OR REPLACE FUNCTION public.set_message_important(
    p_message_id UUID,
    p_is_important BOOLEAN
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
    changed_count INTEGER;
BEGIN
    IF auth.uid() IS NULL OR p_is_important IS NULL THEN
        RAISE EXCEPTION 'A signed-in user and valid importance value are required.';
    END IF;

    UPDATE public.messages
    SET is_important = p_is_important
    WHERE id = p_message_id
      AND couple_id = public.get_my_couple_id();

    GET DIAGNOSTICS changed_count = ROW_COUNT;
    RETURN changed_count = 1;
END;
$$;

ALTER TABLE public.messages REPLICA IDENTITY FULL;
ALTER TABLE public.memories REPLICA IDENTITY FULL;
ALTER TABLE public.shared_locations REPLICA IDENTITY FULL;
ALTER TABLE public.shared_diary_entries REPLICA IDENTITY FULL;
ALTER TABLE public.couple_presence REPLICA IDENTITY FULL;
ALTER TABLE public.app_notifications REPLICA IDENTITY FULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'messages'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'memories'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.memories;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'shared_locations'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.shared_locations;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'shared_diary_entries'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.shared_diary_entries;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'couple_presence'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.couple_presence;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'app_notifications'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.app_notifications;
    END IF;
END;
$$;

DROP POLICY IF EXISTS "Authenticated users can upload chat media" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can view chat media" ON storage.objects;
DROP POLICY IF EXISTS "chat_attachments_pair_insert" ON storage.objects;
DROP POLICY IF EXISTS "chat_attachments_pair_select" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can upload memories" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can view memories" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can delete memories" ON storage.objects;
DROP POLICY IF EXISTS "memories_pair_insert" ON storage.objects;
DROP POLICY IF EXISTS "memories_pair_select" ON storage.objects;
DROP POLICY IF EXISTS "memories_pair_delete" ON storage.objects;

INSERT INTO storage.buckets (
    id, name, public, file_size_limit, allowed_mime_types
)
VALUES
    (
        'avatars',
        'avatars',
        FALSE,
        5242880,
        ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp']::TEXT[]
    ),
    (
        'chat-attachments',
        'chat-attachments',
        FALSE,
        20971520,
        ARRAY[
            'image/jpeg', 'image/jpg', 'image/png', 'image/webp', 'image/heic',
            'image/heif', 'image/gif', 'video/mp4', 'video/quicktime',
            'video/webm', 'video/mov', 'video/3gp', 'video/3gpp',
            'video/m4v', 'video/x-m4v'
        ]::TEXT[]
    ),
    (
        'memories',
        'memories',
        FALSE,
        10485760,
        ARRAY[
            'image/jpeg', 'image/jpg', 'image/png', 'image/webp', 'image/heic',
            'image/heif', 'image/gif'
        ]::TEXT[]
    )
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    public = FALSE,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS avatars_insert_own_path ON storage.objects;
CREATE POLICY avatars_insert_own_path
    ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'avatars'
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
        AND cardinality(storage.foldername(name)) = 1
        AND split_part(name, '/', 2) ~ '^avatar_[0-9]+\.(jpg|jpeg|png|webp)$'
    );

DROP POLICY IF EXISTS avatars_select_self_or_partner ON storage.objects;
CREATE POLICY avatars_select_self_or_partner
    ON storage.objects
    FOR SELECT TO authenticated
    USING (
        bucket_id = 'avatars'
        AND cardinality(storage.foldername(name)) = 1
        AND (
            (storage.foldername(name))[1] = auth.uid()::TEXT
            OR (storage.foldername(name))[1] = public.get_my_partner_id()::TEXT
        )
    );

DROP POLICY IF EXISTS avatars_update_own_path ON storage.objects;
CREATE POLICY avatars_update_own_path
    ON storage.objects
    FOR UPDATE TO authenticated
    USING (
        bucket_id = 'avatars'
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
        AND cardinality(storage.foldername(name)) = 1
    )
    WITH CHECK (
        bucket_id = 'avatars'
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
        AND cardinality(storage.foldername(name)) = 1
        AND split_part(name, '/', 2) ~ '^avatar_[0-9]+\.(jpg|jpeg|png|webp)$'
    );

DROP POLICY IF EXISTS avatars_delete_own_path ON storage.objects;
CREATE POLICY avatars_delete_own_path
    ON storage.objects
    FOR DELETE TO authenticated
    USING (
        bucket_id = 'avatars'
        AND (storage.foldername(name))[1] = auth.uid()::TEXT
        AND cardinality(storage.foldername(name)) = 1
    );

DROP POLICY IF EXISTS chat_attachments_insert_own_path ON storage.objects;
CREATE POLICY chat_attachments_insert_own_path
    ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'chat-attachments'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
        AND split_part(name, '/', 2) ~ (
            '^' || auth.uid()::TEXT || '_[0-9]+\.[A-Za-z0-9]{1,10}$'
        )
    );

DROP POLICY IF EXISTS chat_attachments_select_couple ON storage.objects;
CREATE POLICY chat_attachments_select_couple
    ON storage.objects
    FOR SELECT TO authenticated
    USING (
        bucket_id = 'chat-attachments'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
    );

DROP POLICY IF EXISTS chat_attachments_delete_own_path ON storage.objects;
CREATE POLICY chat_attachments_delete_own_path
    ON storage.objects
    FOR DELETE TO authenticated
    USING (
        bucket_id = 'chat-attachments'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
        AND split_part(name, '/', 2) ~ (
            '^' || auth.uid()::TEXT || '_[0-9]+\.[A-Za-z0-9]{1,10}$'
        )
    );

DROP POLICY IF EXISTS memories_storage_insert_own_path ON storage.objects;
CREATE POLICY memories_storage_insert_own_path
    ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'memories'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
        AND split_part(name, '/', 2) ~ (
            '^' || auth.uid()::TEXT || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$'
        )
    );

DROP POLICY IF EXISTS memories_storage_select_couple ON storage.objects;
CREATE POLICY memories_storage_select_couple
    ON storage.objects
    FOR SELECT TO authenticated
    USING (
        bucket_id = 'memories'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
    );

DROP POLICY IF EXISTS memories_storage_update_own_path ON storage.objects;
CREATE POLICY memories_storage_update_own_path
    ON storage.objects
    FOR UPDATE TO authenticated
    USING (
        bucket_id = 'memories'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
        AND split_part(name, '/', 2) ~ (
            '^' || auth.uid()::TEXT || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$'
        )
    )
    WITH CHECK (
        bucket_id = 'memories'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
        AND split_part(name, '/', 2) ~ (
            '^' || auth.uid()::TEXT || '_[0-9]+\.(jpg|jpeg|png|webp|heic|heif|gif)$'
        )
    );

DROP POLICY IF EXISTS memories_storage_delete_couple ON storage.objects;
CREATE POLICY memories_storage_delete_couple
    ON storage.objects
    FOR DELETE TO authenticated
    USING (
        bucket_id = 'memories'
        AND (storage.foldername(name))[1] = public.get_my_couple_id()::TEXT
        AND cardinality(storage.foldername(name)) = 1
    );

REVOKE ALL ON FUNCTION public.get_my_couple_id() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_my_partner_id() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_my_partner(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_active_couple_member(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.enforce_two_active_couple_members() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_my_pairing_info() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_pair_request(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_pair_request(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mark_messages_as_read(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.start_my_location_sharing() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_my_location(DOUBLE PRECISION, DOUBLE PRECISION)
    FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.stop_my_location_sharing() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_pair_disconnect_status() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_pair_disconnect() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_pair_disconnect_request() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.decline_pair_disconnect_request() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.finalize_pair_disconnect(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.can_finalize_pair_disconnect(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.enqueue_partner_notification(UUID, UUID, TEXT, UUID)
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_partner_of_message()
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_partner_of_diary_entry()
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.update_my_presence() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.clear_my_presence() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_message_important(UUID, BOOLEAN)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_couple_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_partner_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_my_partner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_active_couple_member(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_pairing_info() TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_pair_invite() TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_pairing(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_pair_requests() TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_pair_request(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_pair_request(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_messages_as_read(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_my_location_sharing() TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_my_location(DOUBLE PRECISION, DOUBLE PRECISION)
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.stop_my_location_sharing() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_pair_disconnect_status() TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_pair_disconnect() TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_pair_disconnect_request() TO authenticated;
GRANT EXECUTE ON FUNCTION public.decline_pair_disconnect_request() TO authenticated;
GRANT EXECUTE ON FUNCTION public.finalize_pair_disconnect(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.can_finalize_pair_disconnect(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.update_my_presence() TO authenticated;
GRANT EXECUTE ON FUNCTION public.clear_my_presence() TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_message_important(UUID, BOOLEAN)
    TO authenticated;
GRANT SELECT ON TABLE public.couples TO service_role;
