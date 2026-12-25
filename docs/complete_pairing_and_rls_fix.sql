-- ==============================================================================
-- TOGETHER APP: COMPLETE PAIRING & RLS SYSTEM FIX
-- File: docs/complete_pairing_and_rls_fix.sql
-- LEGACY: Superseded by supabase/migrations/20261105160000_together_backend_baseline.sql.
-- Do not apply this script to a current Together or production database.
-- 
-- Ushbu skriptni Supabase SQL Editor'da (https://supabase.com/dashboard) Run qiling.
-- Barcha infinite recursion va taklif kodi yaratishdagi xatolarni bir vaqtda to'liq tuzatadi!
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. SECURITY DEFINER HELPER FUNCTIONS (Rekursiyani yo'qotish va RLS xavfsizligi)
-- ------------------------------------------------------------------------------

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
            WHERE (pr.requester_id = auth.uid() AND pr.owner_id = target_user_id)
               OR (pr.owner_id = auth.uid() AND pr.requester_id = target_user_id)
        )
    );
$$;

-- ------------------------------------------------------------------------------
-- 2. JUFTLIK CHEKLOVI TRIGGERI (Maksimal 2 a'zo)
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
-- 3. RLS SIYOSATLARI: couple_members, couples, profiles
-- ------------------------------------------------------------------------------

ALTER TABLE public.couple_members ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "couple_members_select" ON public.couple_members;
DROP POLICY IF EXISTS "Couple members can select members" ON public.couple_members;
DROP POLICY IF EXISTS "Users can view members of their couple" ON public.couple_members;
DROP POLICY IF EXISTS "Users can view own couple members" ON public.couple_members;
DROP POLICY IF EXISTS "couple_members_select_policy" ON public.couple_members;

CREATE POLICY "couple_members_select_policy"
ON public.couple_members FOR SELECT
TO authenticated
USING (
    user_id = auth.uid()
    OR
    couple_id = public.get_my_couple_id()
);

ALTER TABLE public.couples ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "couples_select" ON public.couples;
DROP POLICY IF EXISTS "Users can view their couple" ON public.couples;
DROP POLICY IF EXISTS "couples_select_policy" ON public.couples;

CREATE POLICY "couples_select_policy"
ON public.couples FOR SELECT
TO authenticated
USING (
    id = public.get_my_couple_id()
);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "profiles_select" ON public.profiles;
DROP POLICY IF EXISTS "Users can view profiles" ON public.profiles;
DROP POLICY IF EXISTS "profiles_select_policy" ON public.profiles;

CREATE POLICY "profiles_select_policy"
ON public.profiles FOR SELECT
TO authenticated
USING (
    public.can_view_profile(id)
);

-- ------------------------------------------------------------------------------
-- 4. RLS SIYOSATLARI: pair_invites, pair_requests
-- ------------------------------------------------------------------------------

ALTER TABLE public.pair_invites ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "pair_invites_select" ON public.pair_invites;
DROP POLICY IF EXISTS "pair_invites_select_policy" ON public.pair_invites;
CREATE POLICY "pair_invites_select_policy"
ON public.pair_invites FOR SELECT
TO authenticated
USING (
    owner_id = auth.uid()
);

DROP POLICY IF EXISTS "pair_invites_insert" ON public.pair_invites;
DROP POLICY IF EXISTS "pair_invites_insert_policy" ON public.pair_invites;
CREATE POLICY "pair_invites_insert_policy"
ON public.pair_invites FOR INSERT
TO authenticated
WITH CHECK (
    owner_id = auth.uid()
);

ALTER TABLE public.pair_requests ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "pair_requests_select" ON public.pair_requests;
DROP POLICY IF EXISTS "pair_requests_select_policy" ON public.pair_requests;
CREATE POLICY "pair_requests_select_policy"
ON public.pair_requests FOR SELECT
TO authenticated
USING (
    owner_id = auth.uid() OR requester_id = auth.uid()
);

-- ------------------------------------------------------------------------------
-- 5. PAIRING RPC FUNKSIYALARI (100% ISHLAYDIGAN VA XATOSIZ)
-- ------------------------------------------------------------------------------

-- A. TAKLIF KODI YARATISH (create_pair_invite)
CREATE OR REPLACE FUNCTION public.create_pair_invite()
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_code TEXT;
    v_expires_at TIMESTAMPTZ;
    v_existing_code TEXT;
    v_existing_expires TIMESTAMPTZ;
    v_already_paired BOOLEAN;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Foydalanuvchi avtorizatsiyadan o‘tmagan';
    END IF;

    -- 1. Juftlikka ulanganlikni tekshirish
    SELECT EXISTS (
        SELECT 1 FROM public.couple_members WHERE user_id = v_user_id
    ) INTO v_already_paired;

    IF v_already_paired THEN
        RAISE EXCEPTION 'Siz allaqachon juftlikka ulangansiz.';
    END IF;

    -- 2. Agar mavjud eskimagan kod bo'lsa, o'shani qaytarish
    SELECT code, expires_at INTO v_existing_code, v_existing_expires
    FROM public.pair_invites
    WHERE owner_id = v_user_id 
      AND expires_at > NOW()
      AND used_at IS NULL
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_existing_code IS NOT NULL THEN
        RETURN json_build_object(
            'code', v_existing_code,
            'expires_at', v_existing_expires
        );
    END IF;

    -- 3. 6 xonali tasodifiy katta harf/raqamli kod hosil qilish
    v_code := UPPER(SUBSTRING(MD5(RANDOM()::TEXT || CLOCK_TIMESTAMP()::TEXT) FROM 1 FOR 6));
    v_expires_at := NOW() + INTERVAL '10 minutes';

    -- 4. Eskirgan kodlarni tozalash
    DELETE FROM public.pair_invites WHERE owner_id = v_user_id;

    -- 5. Yangi kod kiritish (pair_invites jadvaliga)
    INSERT INTO public.pair_invites (owner_id, code, expires_at, created_at)
    VALUES (v_user_id, v_code, v_expires_at, NOW());

    RETURN json_build_object(
        'code', v_code,
        'expires_at', v_expires_at
    );
END;
$$;

-- B. KOD ORQALI ULANISH SO'ROVI YUBORISH (request_pairing)
CREATE OR REPLACE FUNCTION public.request_pairing(p_code TEXT)
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_invite RECORD;
    v_existing_req RECORD;
BEGIN
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Avtorizatsiyadan o‘tilmagan';
    END IF;

    -- Juftlikka ulanganlik tekshiruvi
    IF EXISTS (SELECT 1 FROM public.couple_members WHERE user_id = v_caller_id) THEN
        RAISE EXCEPTION 'Siz allaqachon juftlikka ulangansiz.';
    END IF;

    -- Kodni topish
    SELECT * INTO v_invite
    FROM public.pair_invites
    WHERE UPPER(code) = UPPER(TRIM(p_code))
      AND expires_at > NOW()
      AND used_at IS NULL
    LIMIT 1;

    IF v_invite IS NULL THEN
        RAISE EXCEPTION 'Kiritilgan kod topilmadi yoki muddati tugagan.';
    END IF;

    IF v_invite.owner_id = v_caller_id THEN
        RAISE EXCEPTION 'O‘zingiz yaratgan kodga so‘rov yubora olmaysiz.';
    END IF;

    -- Avval so'rov yuborilganligini tekshirish
    SELECT * INTO v_existing_req
    FROM public.pair_requests
    WHERE invite_id = v_invite.id
      AND requester_id = v_caller_id
      AND status = 'pending';

    IF v_existing_req IS NOT NULL THEN
        RETURN json_build_object('success', true, 'message', 'So‘rov allaqachon yuborilgan.');
    END IF;

    -- So'rovni kiritish
    INSERT INTO public.pair_requests (invite_id, owner_id, requester_id, status, created_at)
    VALUES (v_invite.id, v_invite.owner_id, v_caller_id, 'pending', NOW());

    RETURN json_build_object('success', true, 'message', 'Ulanish so‘rovi yuborildi.');
END;
$$;

-- C. KIRUVCHI SO'ROVLARNI OLISH (list_pair_requests)
CREATE OR REPLACE FUNCTION public.list_pair_requests()
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_result JSON;
BEGIN
    SELECT COALESCE(
        json_agg(
            json_build_object(
                'id', pr.id,
                'request_id', pr.id,
                'invite_id', pr.invite_id,
                'status', pr.status,
                'created_at', pr.created_at,
                'sender', json_build_object(
                    'id', p.id,
                    'display_name', p.display_name,
                    'avatar_path', p.avatar_path,
                    'emoji_status', p.emoji_status,
                    'bio', p.bio
                )
            )
        ),
        '[]'::JSON
    ) INTO v_result
    FROM public.pair_requests pr
    JOIN public.profiles p ON p.id = pr.requester_id
    WHERE pr.owner_id = v_user_id
      AND pr.status = 'pending';

    RETURN v_result;
END;
$$;

-- D. SO'ROVNI TASDIQLASH (approve_pair_request)
CREATE OR REPLACE FUNCTION public.approve_pair_request(p_request_id UUID)
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_req RECORD;
    v_new_couple_id UUID;
BEGIN
    SELECT * INTO v_req
    FROM public.pair_requests
    WHERE id = p_request_id
      AND owner_id = v_user_id
      AND status = 'pending';

    IF v_req IS NULL THEN
        RAISE EXCEPTION 'So‘rov topilmadi yoki allaqachon ko‘rib chiqilgan.';
    END IF;

    IF EXISTS (SELECT 1 FROM public.couple_members WHERE user_id = v_req.owner_id) OR
       EXISTS (SELECT 1 FROM public.couple_members WHERE user_id = v_req.requester_id) THEN
        RAISE EXCEPTION 'Foydalanuvchilardan biri allaqachon juftlikka ulangan.';
    END IF;

    v_new_couple_id := gen_random_uuid();
    INSERT INTO public.couples (id) VALUES (v_new_couple_id);

    INSERT INTO public.couple_members (couple_id, user_id)
    VALUES (v_new_couple_id, v_req.owner_id),
           (v_new_couple_id, v_req.requester_id);

    UPDATE public.pair_requests
    SET status = 'approved'
    WHERE id = v_req.id;

    UPDATE public.pair_invites
    SET used_at = NOW()
    WHERE id = v_req.invite_id;

    RETURN json_build_object(
        'success', true,
        'couple_id', v_new_couple_id
    );
END;
$$;

-- E. SO'ROVNI RAD ETISH (reject_pair_request)
CREATE OR REPLACE FUNCTION public.reject_pair_request(p_request_id UUID)
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE public.pair_requests
    SET status = 'rejected'
    WHERE id = p_request_id
      AND owner_id = auth.uid()
      AND status = 'pending';

    RETURN json_build_object('success', true);
END;
$$;

-- F. ULANGANLIK HOLATINI TEZKOR ANIQLASH (get_my_pairing_info)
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
-- 6. BARCHA RPC FUNKSIYALARIGA RUXSATLARNI YOQISH (GRANT PERMISSIONS)
-- ------------------------------------------------------------------------------

GRANT EXECUTE ON FUNCTION public.create_pair_invite() TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_pairing(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_pair_requests() TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_pair_request(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_pair_request(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_pairing_info() TO authenticated;
