# Together ma’lumotlar bazasi arxitekturasi

## Kanonik boshlang‘ich sxema

Yangi, toza bazaning yagona versiyalangan manbasi:

`supabase/migrations/20261105160000_together_backend_baseline.sql`

Ilgari ishlatilgan yetti migratsiya o‘zgartirilmay
`supabase/migrations_archive/` ichida saqlangan. Eski pairing/chat/memory SQL
fayllari ham tarixiy material; yangi projectga ularni alohida qo‘llamang.

## Ma’lumotlar modeli

- `auth.users` bilan 1:1 `profiles`; auth triggeri minimal profil yaratadi.
- `couple_members.user_id` primary key bo‘lgani uchun foydalanuvchi faqat bitta
  faol juftlikka a’zo bo‘la oladi.
- Juftlikni faqat `approve_pair_request` yaratadi; foydalanuvchi ID’lari
  `auth.uid()` dan olinadi, ikki membership bir tranzaksiyada qo‘shiladi.
- Couple qatori qulflanadigan trigger bir vaqtda uchinchi a’zoning qo‘shilishini
  ham rad etadi. Tasdiqlashda juft foydalanuvchilar deterministik tartibda
  advisory-lock qilinadi.
- Chat, xotira, joylashuv va disconnect tasdiqlari couple FK’lari bilan
  kaskadli o‘chadi.
- Umumiy kundalik yozuvlari va oluvchiga yo‘naltirilgan ilova bildirishnomalari
  ham juftlik FK’i bilan kaskadli o‘chadi; yozuv yaratilganda sherik uchun
  bildirishnoma trigger orqali yaratiladi.
- `couple_presence` faqat heartbeat saqlaydi; ilova 25 soniyada yangilaydi,
  75 soniyadan eski qiymat online deb ko‘rsatilmaydi. Qurilma jarayoni
  kutilmaganda to‘xtasa, online holati o‘z-o‘zidan eskiradi.
- Muhim xabar belgisi faqat joriy faol juftlik ichidagi RPC orqali o‘zgaradi.
- Invite kodi 32 belgili, odam o‘qishi oson alifbodan 6 tasodifiy belgi (30 bit)
  bo‘lib, 10 daqiqada eskiradi; ishlatilgan yoki eskirgan kod qayta
  ishlatilmaydi.

## Xavfsizlik dizayni

- Barcha `public` ilova jadvallarida RLS yoqilgan; `anon` va `PUBLIC` uchun
  jadvallar hamda RPC execute ruxsatlari bekor qilingan.
- `SECURITY DEFINER` funksiya search path’lari qat’iy belgilangan; jadval
  nomlari schema-qualified. RLS helper’lari faqat kerakli authenticated
  caller’ga grant qilinadi.
- Message receipt va location write jadvallariga bevosita UPDATE/INSERT
  ruxsati yo‘q; caller’ni RPC `auth.uid()`-dan oladi.
- Storage upload yo‘llari foydalanuvchi/juftlik ID bilan bog‘langan; bucket’lar
  private va MIME/hajm limiti migration hamda local config’da belgilangan.

## Realtime

`messages`, `memories`, `shared_locations`, `shared_diary_entries`,
`couple_presence` va `app_notifications` `supabase_realtime` publication’ga
qo‘shiladi. RLS SELECT siyosatlari Postgres Changes orqali yuboriladigan
qatorlarni juftlik yoki notification oluvchisi doirasida saqlaydi.

## Ikki bosqichli juftlikni uzish va Storage

`request_pair_disconnect()` ikkala a’zodan alohida tasdiq kutadi. Ikkinchi
tasdiqda `couples.status='disconnecting'` bo‘ladi; bu holat barcha faol
couple-scoped RLS o‘qishlarini darhol to‘sadi. `public.couples` UPDATE uchun
Supabase Database Webhook `couple-storage-cleanup` Edge Function’ni chaqiradi.
Funksiya `chat-attachments` va `memories` bucketlaridagi
`{couple_id}/...` fayllarni Storage API orqali o‘chiradi, so‘ng
`service_role`-ga cheklangan `finalize_pair_disconnect()` relational
ma’lumotlarni kaskad bilan o‘chiradi.

Storage API amali va PostgreSQL tranzaksiyasi bitta atomar tranzaksiya emas.
Webhook/Edge Function sozlanmasa yoki xato qilsa, couple `disconnecting`
holatida qoladi va ma’lumotlar RLS bilan yopiq bo‘ladi; saqlangan fayllar
o‘chmay qolishi mumkin. Deploydan oldin webhookni ulab, uni sinash shart.
Avatar yo‘li foydalanuvchiga tegishli, couple’ga emas, shuning uchun juftlik
uzilganda avatar o‘chirilmaydi.

## Qamrov chegaralari

- `notes` hozircha qurilma ichidagi `SharedPreferences` ma’lumoti.
- Umumiy kundalik `shared_diary_entries` jadvalida; eski qurilma eslatmalari
  alohida “Shaxsiy” bo‘limida saqlanib qoladi.
- Bildirishnomalar foreground ilova ichidagi oqimdir. Fon push, FCM/APNs,
  tokenlarni ro‘yxatdan o‘tkazish va delivery retry bu MVP’da yo‘q.
- Presence yurak urishiga asoslangan taxminiy holat; offline/reconnect,
  fon servis cheklovlari va tarmoq uzilishlari sabab mutlaq real vaqt
  kafolatlanmaydi.
- Chat/xotira metadata’si alohida o‘chirilganda frontend Storage obyektini
  o‘chirmaydi. Juftlik uzish worker’i butun couple prefiksini tozalaydi;
  alohida obyektlar uchun orphan cleanup keyingi integratsion ishdir.
- Supabase’ning haqiqiy remote schema, storage policies, Auth users, webhook
  va Realtime sozlamalari ushbu lokal migratsiya bilan avtomatik
  tasdiqlanmaydi.
