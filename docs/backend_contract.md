# Flutter–Supabase backend kontrakti

Ushbu hujjat joriy `lib/` manbalarida ishlatilgan Supabase kontraktini va
`supabase/migrations/20261105160000_together_backend_baseline.sql` bilan
yaratiladigan sxemani qayd etadi. SQL backup yoki eski, endi
`supabase/migrations_archive/` ichida saqlanadigan migratsiyalar yakuniy kontrakt
hisoblanmaydi.

## Jadvallar

`UUID` ustunlarida ko‘rsatilgan default `gen_random_uuid()`; vaqt ustunlarining
defaulti `now()`. RLS barcha ilova jadvallarida yoqilgan.

| Jadval | Ustunlar va turlar | Kalitlar va cheklovlar |
|---|---|---|
| `profiles` | `id UUID NOT NULL`; `display_name TEXT NOT NULL DEFAULT ''`; `bio TEXT NULL`; `phone_number TEXT NULL`; `emoji_status TEXT NULL`; `avatar_path TEXT NULL`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `id` PK, `auth.users(id)` ga `ON DELETE CASCADE`; matn uzunligi tekshiruvlari. Auth foydalanuvchisi yaratilganda profil avtomatik hosil bo‘ladi. |
| `couples` | `id UUID NOT NULL DEFAULT gen_random_uuid()`; `status TEXT NOT NULL DEFAULT 'active'`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `id` PK; `status` faqat `active` yoki `disconnecting`. |
| `couple_members` | `user_id UUID NOT NULL`; `couple_id UUID NOT NULL`; `joined_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `user_id` PK (bir foydalanuvchi bir vaqtda faqat bitta juftlikda); ikkala ID FK, juftlik o‘chirilsa a’zolik o‘chadi. Couple uchun alohida indeks va ikki a’zodan oshirmaydigan qulflovchi trigger bor. |
| `pair_invites` | `id UUID NOT NULL DEFAULT gen_random_uuid()`; `owner_id UUID NOT NULL`; `code TEXT NOT NULL`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; `expires_at TIMESTAMPTZ NOT NULL`; `used_at TIMESTAMPTZ NULL` | `id` PK; kod UNIQUE, katta harfdagi 6 belgili Crockford-uslubidagi alifbo; `owner_id → auth.users` CASCADE; muddati yaratilgan vaqtdan keyin bo‘lishi shart. |
| `pair_requests` | `id UUID NOT NULL DEFAULT gen_random_uuid()`; `invite_id UUID NOT NULL`; `sender_id UUID NOT NULL`; `receiver_id UUID NOT NULL`; `status TEXT NOT NULL DEFAULT 'pending'`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `id` PK; `invite_id → pair_invites`; `sender_id` va `receiver_id → profiles`; `sender_id <> receiver_id`; status `pending/approved/rejected`; har bir jo‘natuvchiga bir vaqtda ko‘pi bilan bitta pending so‘rov. `pair_requests_sender_id_fkey` Flutter fallback’ini qo‘llaydi. |
| `messages` | `id UUID NOT NULL DEFAULT gen_random_uuid()`; `couple_id UUID NOT NULL`; `sender_id UUID NOT NULL`; `content TEXT NULL`; `media_url TEXT NULL`; `media_type TEXT NOT NULL DEFAULT 'text'`; `is_read BOOLEAN NOT NULL DEFAULT false`; `read_at TIMESTAMPTZ NULL`; `is_deleted BOOLEAN NOT NULL DEFAULT false`; `is_important BOOLEAN NOT NULL DEFAULT false`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `id` PK; `couple_id → couples` va `sender_id → auth.users`, ikkalasi CASCADE; turi `text/image/video`; matn yoki media bo‘sh bo‘lmasligi; media turi va yo‘li mos bo‘lishi; o‘qilgan xabarda `read_at` bo‘lishi kerak. |
| `memories` | `id UUID NOT NULL DEFAULT gen_random_uuid()`; `couple_id UUID NOT NULL`; `user_id UUID NOT NULL`; `image_url TEXT NOT NULL`; `caption TEXT NULL`; `memory_date TIMESTAMPTZ NOT NULL DEFAULT now()`; `is_favorite BOOLEAN NOT NULL DEFAULT false`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `id` PK; `couple_id → couples`, `user_id → auth.users`, CASCADE; rasm yo‘li `{couple_id}/{user_id}_{timestamp}.{ext}` formatida. |
| `shared_locations` | `user_id UUID NOT NULL`; `couple_id UUID NOT NULL`; `latitude DOUBLE PRECISION NULL`; `longitude DOUBLE PRECISION NULL`; `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `user_id` PK; ikkala FK CASCADE; koordinatalar juft bo‘lib, kenglik `-90..90`, uzunlik `-180..180`. |
| `shared_diary_entries` | `id UUID NOT NULL DEFAULT gen_random_uuid()`; `couple_id UUID NOT NULL`; `author_id UUID NOT NULL`; `title TEXT NOT NULL DEFAULT ''`; `body TEXT NOT NULL`; `entry_date DATE NOT NULL DEFAULT CURRENT_DATE`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; `updated_at TIMESTAMPTZ NOT NULL DEFAULT now()` | Juftlik o‘chirilganda kaskad; sarlavha 160, matn 12 000 belgigacha; matn bo‘sh bo‘lmasligi; faqat muallif o‘z yozuvini o‘zgartiradi/o‘chiradi. |
| `couple_presence` | `user_id UUID NOT NULL`; `couple_id UUID NOT NULL`; `last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `user_id` PK; bevosita yozish yo‘q, faqat heartbeat/clear RPC; online holat 75 soniyagacha yangi heartbeat bo‘lsa ko‘rsatiladi. |
| `app_notifications` | `id UUID NOT NULL DEFAULT gen_random_uuid()`; `couple_id UUID NOT NULL`; `recipient_id UUID NOT NULL`; `actor_id UUID NOT NULL`; `kind TEXT NOT NULL`; `reference_id UUID NOT NULL`; `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; `read_at TIMESTAMPTZ NULL` | Turlari `message/diary`; trigger juftiga yozuv yaratilganda xabarnoma yaratadi; faqat oluvchi o‘qiydi va o‘qilgan deb belgilaydi. |
| `couple_disconnect_approvals` | `couple_id UUID NOT NULL`; `user_id UUID NOT NULL`; `requested_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `(couple_id,user_id)` PK; FK’lar CASCADE; jadvalga klient uchun to‘g‘ridan-to‘g‘ri ruxsat yo‘q. |

Asosiy indekslar: `couple_members(couple_id)`,
`pair_invites(owner_id, expires_at DESC)`, pending so‘rovlar uchun qisman UNIQUE
indeks, `pair_requests(receiver_id,status,created_at DESC)`,
`messages(couple_id,created_at)`, `memories(couple_id,memory_date DESC,created_at
DESC)`, `shared_locations(couple_id)`, `shared_diary_entries(couple_id,entry_date
DESC,created_at DESC)`, hamda o‘qilmagan bildirishnomalar indeksi.

## RPC kontrakti

| Funksiya | Argumentlar | Natija | Frontend kutishi |
|---|---|---|---|
| `get_my_pairing_info()` | yo‘q | `JSONB` | `is_paired`; juft bo‘lsa `couple_id`, `partner_id`, hamda maxfiy bo‘lmagan `partner_profile` (`id`, `display_name`, `bio`, `emoji_status`, `avatar_path`). |
| `create_pair_invite()` | yo‘q | `TABLE(code TEXT, expires_at TIMESTAMPTZ)` | Bir martalik, 10 daqiqalik 6-belgili kod. |
| `request_pairing(p_code TEXT)` | `p_code` | `UUID` | Yangi yoki mavjud pending so‘rov ID’si; kod katta harfga normalizatsiya qilinadi. |
| `list_pair_requests()` | yo‘q | `TABLE(request_id UUID, requester_id UUID, requester_name TEXT, created_at TIMESTAMPTZ)` | Faqat joriy foydalanuvchi qabul qilishi mumkin bo‘lgan pending so‘rovlar. |
| `approve_pair_request(p_request_id UUID)` | `UUID` | `UUID` | Yangi `couple_id`; faqat `receiver_id` tasdiqlay oladi. |
| `reject_pair_request(p_request_id UUID)` | `UUID` | `BOOLEAN` | Faqat egasi bo‘lgan qabul qiluvchi rad etishi mumkin. |
| `mark_messages_as_read(p_couple_id UUID)` | `UUID` | `VOID` | Faqat shu faol juftlikdagi boshqa a’zolar yuborgan xabarlarga receipt qo‘yadi. |
| `update_my_presence()` | yo‘q | `VOID` | Joriy foydalanuvchining faol juftlikdagi heartbeat vaqtini yangilaydi. |
| `clear_my_presence()` | yo‘q | `VOID` | Joriy foydalanuvchining online qatorini o‘chiradi. |
| `set_message_important(p_message_id UUID, p_is_important BOOLEAN)` | xabar ID va holat | `BOOLEAN` | Faqat o‘z faol juftligidagi xabarni belgilaydi; boshqa juftlikdagi ID uchun `false`. |
| `start_my_location_sharing()` | yo‘q | `VOID` | Faqat faol juftlik a’zosi; boshlang‘ich koordinatalar `NULL`. |
| `update_my_location(p_latitude DOUBLE PRECISION, p_longitude DOUBLE PRECISION)` | koordinatalar | `VOID` | Faqat oldin o‘z roziligi bilan yoqilgan joriy foydalanuvchi qatorini o‘zgartiradi. |
| `stop_my_location_sharing()` | yo‘q | `VOID` | Faqat o‘z qatorini o‘chiradi; juftlik faolligi talab qilinmaydi. |
| `get_pair_disconnect_status()` | yo‘q | `JSONB` | `requested_by_me`, `requested_by_partner` boolean maydonlari. |
| `request_pair_disconnect()` | yo‘q | `BOOLEAN` | Birinchi tasdiqda `false`; ikkinchi alohida tasdiqda `true` va juftlikni `disconnecting` holatiga o‘tkazadi. |
| `cancel_pair_disconnect_request()` | yo‘q | `VOID` | Faqat o‘z pending tasdig‘ini bekor qiladi. |
| `decline_pair_disconnect_request()` | yo‘q | `VOID` | Faqat sherikning pending tasdig‘ini rad qiladi. |

`finalize_pair_disconnect(p_couple_id UUID)` va
`can_finalize_pair_disconnect(p_couple_id UUID)` faqat `service_role` bilan
ishlaydigan ichki cleanup RPC’lar; Flutter ularni chaqirmaydi.

## RLS va amallar

- `profiles`: foydalanuvchi o‘z profilini yozadi; faqat o‘zi va faol sherigi
  o‘qiydi. Pairing RPC sherik profilidan telefon kabi maydonlarni qaytarmaydi.
- `couple_members`, `couples`: faqat o‘z faol juftligi ko‘rinadi; a’zolikni
  klient bevosita qo‘sha/o‘chira olmaydi.
- `pair_requests`: jo‘natuvchi va qabul qiluvchi faqat o‘z so‘rovini o‘qiydi;
  yozish/tasdiqlash RPC orqali.
- `messages`: faol juftlik SELECT; o‘z ID’si bilan INSERT; faqat jo‘natuvchi
  DELETE. To‘g‘ridan-to‘g‘ri UPDATE yo‘q; receipt va muhim belgi RPC orqali.
- `shared_diary_entries`: juftlik a’zolari SELECT; foydalanuvchi faqat o‘z
  nomidan yozadi, o‘z yozuvini yangilaydi/o‘chiradi.
- `couple_presence`: faol juftlik SELECT; yozish faqat authenticated heartbeat
  RPC orqali.
- `app_notifications`: oluvchi faqat o‘z faol juftligining bildirishnomalarini
  SELECT qiladi va faqat o‘qilgan vaqtini yangilaydi; yaratish trigger orqali.
- `memories`: faol juftlik SELECT/INSERT/DELETE; favorite’ni o‘zgartirishga
  ruxsat beriladi, boshqa ustunlarni UPDATE qilishga emas.
- `shared_locations`: faol juftlik SELECT; INSERT/UPDATE/DELETE faqat
  rozilikka asoslangan RPC orqali.
- `pair_invites` va `couple_disconnect_approvals`: klientga jadval ruxsati
  berilmaydi.

## Realtime

- `public.messages`: `supabase_realtime`, Flutter `event: *`,
  `couple_id=eq.<faol couple id>` filtri.
- `public.memories`: `supabase_realtime`, Flutter `event: *`,
  `couple_id=eq.<faol couple id>` filtri.
- `public.shared_locations`: `supabase_realtime`; Flutter `.stream(primaryKey:
  ['user_id']).eq('couple_id', coupleId)` ishlatadi.
- `public.shared_diary_entries`: juftlik bo‘yicha; yozuvlar o‘zgarishini
  sherigiga ham yetkazadi.
- `public.couple_presence`: juftlik bo‘yicha; heartbeat va sherik holati.
- `public.app_notifications`: `recipient_id` bo‘yicha; RLS faqat oluvchiga
  ko‘rsatadi.
- Ushbu jadvallarda eski qatorni filtrlash uchun `REPLICA IDENTITY FULL`;
  satrlarni kim olishi RLS SELECT siyosati bilan cheklanadi.
- Chat typing alohida Realtime broadcast bo‘lib, DB jadvaliga yozilmaydi.
- Bildirishnomalar hozir ilova ochiq paytdagi Supabase Realtime va ilova ichidagi
  UI bilan cheklangan. FCM/APNs yoki fon rejimidagi push yetkazish mavjud emas;
  bu uchun provider/credentials va haqiqiy qurilmada alohida sozlash-sinov kerak.

## Supabase Storage

Uchala bucket private. Flutter 3600 soniyalik signed URL ishlatadi.

| Bucket | Yo‘l | Amallar | Hajm/MIME cheklovi |
|---|---|---|---|
| `avatars` | `{user_id}/avatar_{timestamp}.{jpg,jpeg,png,webp}` | O‘z avatarini upload/update/delete; o‘zi va faol sherigi signed URL bilan o‘qiydi. | 5 MiB; JPEG/JPG, PNG, WebP. |
| `chat-attachments` | `{couple_id}/{user_id}_{timestamp}.{ext}` | O‘z juftligiga upload; juftlik a’zolari signed URL bilan o‘qiydi; yuboruvchi o‘z obyektini o‘chira oladi. | 20 MiB; image va video allow-list `config.toml` hamda migratsiyada. |
| `memories` | `{couple_id}/{user_id}_{timestamp}.{ext}` | O‘z juftligiga upload/update; juftlik a’zolari signed URL bilan o‘qiydi/o‘chiradi. | 10 MiB; image allow-list `config.toml` hamda migratsiyada. |

Client `messages.media_url` va `memories.image_url` maydonlariga public URL
emas, Storage path yozadi. Flutter xabar yoki xotira metama’lumotini
o‘chirganda Storage obyektini o‘zi o‘chirmaydi; juftlikni uzishda esa alohida
server webhook cleanup talab qilinadi.

## Kontraktdan tashqaridagi mavjud UI

`notes_screen.dart` eslatmalarni faqat `SharedPreferences` ichida saqlaydi;
backend `notes` jadvali yo‘q. `user_presence` migration’i avval bo‘lgan, lekin
Flutter uni chaqirmaydi. Push notifications va muhim/pinned xabarlar ham joriy
frontend kontraktida yo‘q.
