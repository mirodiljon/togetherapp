# Together backend: yakuniy tekshiruv hisoboti

> **Qamrov eslatmasi:** bu hisobot avvalgi backend baseline tekshiruvi
> natijalarini qayd etadi. Undagi “Flutter manbalari o‘zgartirilmadi” va PGlite
> natijalari quyida qo‘shilgan shared diary/presence/notification/important
> message o‘zgarishlarini qamramaydi. Ular lokal kodda tayyorlangan, ammo yangi
> SQL/RLS qismlari hali PostgreSQL/Supabase muhitida qayta bajarilib
> tasdiqlanmagan. Production’ga o‘zgarish kiritilmadi.

## 1. Nimalar tekshirildi

- Flutter’dagi Supabase jadval, RPC, Storage va Realtime chaqiruvlari.
- Avvalgi yetti migratsiya, SQL setup skriptlari, `supabase/config.toml` va
  `supabase/tests/test_rls_security.sql`.
- Ikkita lokal SQL backup; `checksums.csv` dagi SHA-256 qiymatlari mos keldi.
- Yangi baseline migratsiyasi va RLS regression testi PGlite embedded
  PostgreSQL’da.
- Supabase CLI orqali loyiha ref’i, remote migration, provider backup,
  aggregate jadval statistikasi, Edge Function va secret ro‘yxatlari faqat
  o‘qish rejimida.

## 2. Yaratilgan yoki o‘zgartirilgan fayllar

- Yaratildi: [baseline migratsiya](../supabase/migrations/20261105160000_together_backend_baseline.sql)
  va [disconnect Storage cleanup Edge Function](../supabase/functions/couple-storage-cleanup/index.ts).
- Yangilandi: [Supabase config](../supabase/config.toml) va mavjud
  [RLS regression testi](../supabase/tests/test_rls_security.sql).
- Yaratildi: [backend kontrakti](./backend_contract.md),
  [ma’lumotlar bazasi arxitekturasi](./database_architecture.md),
  [xavfsizlik auditi](./security_audit.md),
  [deploy qo‘llanmasi](./deployment_guide.md) va
  [backup/recovery qo‘llanmasi](./backup_and_recovery.md), shuningdek ushbu
  yakuniy hisobot.
- Yangilandi: [README](../README.md); to‘rtta eski qo‘lda bajariladigan SQL
  fayliga “legacy” ogohlantirishi qo‘shildi; oldingi audit tarixiy deb
  belgilandi.
- Avvalgi yetti migratsiya o‘chirilmasdan
  [`supabase/migrations_archive/`](../supabase/migrations_archive/) ichiga
  ko‘chirildi.
- Dart/Flutter manba kodlari o‘zgartirilmadi. `.gitignore` dagi mavjud,
  ushbu ishga aloqasiz o‘zgarish tegilmadi.

## 3. Tayyorlangan SQL migratsiyalar

Yangi, toza bazaning yagona kanonik migratsiyasi:

- `supabase/migrations/20261105160000_together_backend_baseline.sql`

Unda profillar, ikki kishilik pairing, chat, xotiralar, joylashuv,
ikki tomonlama disconnect, RLS/grant’lar, RPC’lar, Storage bucket/policy’lari
va Realtime publication sozlamalari mavjud. Migratsiya remote serverga
qo‘llanmagan. Arxivdagi eski migratsiyalarni yangi bazaga qo‘lda qo‘llamang.

## 4. Xavfsizlik tekshiruvlari

- PGlite’da barcha 9 ilova jadvalida RLS yoqilganligi tasdiqlandi; `anon` va
  begona juftlikning profil/chat/xotira/Storage ma’lumotlariga kirishi,
  bevosita receipt/location o‘zgarishi, uchinchi a’zo qo‘shilishi va bir
  tomonlama disconnect kabi ruxsatsiz holatlar tekshirildi.
- Pairing muvaffaqiyatli bo‘lganda aynan ikki a’zo yaratilishi, faol sherik
  avatari, chat/xotira Storage yuklashi, joylashuv yangilanishi, read receipt
  va disconnect cleanup ketma-ketligi tekshirildi.
- Production’da faqat jadval statistikasi va migration/backup/function/secret
  ro‘yxatlari read-only o‘qildi; shaxsiy qator qiymatlari o‘qilmadi.
- Diff bo‘shliq tekshiruvi va yangilangan fayllarda keng tarqalgan maxfiy kalit
  andozalari qidiruvi toza natija berdi.
- Eski `SECURITY DEFINER` presence funksiyasi remote’da qolgan-qolmagani
  tasdiqlanmadi; `partner_presence_summary` xavfi remote reset yoki sxema
  tekshiruvigacha **noma’lum**.
- Invite urinishlari uchun rate limit qo‘shilmadi. Disconnect cleanup worker
  va webhook deploy/sozlanmadi.

## 5. Muvaffaqiyatli testlar

- `flutter analyze` — xato topilmadi.
- `flutter test` — 5 testning barchasi muvaffaqiyatli.
- PGlite’da baseline migration, RLS regression SQL va 9 jadval bo‘yicha RLS
  tekshiruvi muvaffaqiyatli.
- `supabase/config.toml` TOML sintaksisi va uchta bucket sozlamasi tekshirildi.
- Edge Function uchun `deno check` va `deno lint` muvaffaqiyatli. Type-check
  vaqtida topilgan Storage client generics xatosi tuzatildi.
- Maxfiy kalit andozalari bo‘yicha qidiruvda natija topilmadi.

## 6. Bajarilmagan testlar

- Haqiqiy Supabase Auth/Storage/Realtime muhitida integratsion test
  bajarilmadi.
- Ikki test foydalanuvchisi, Android qurilmasi va Chrome’da offline/reconnect,
  permission revoke hamda yakuniy disconnect webhook oqimi sinovdan
  o‘tkazilmadi. Chrome’da yuqoridagi Realtime/RPC/Maps xatolari sabab
  backend funksiyalarining muvaffaqiyatli ishlashi tasdiqlanmadi.
- Edge Function production’ga deploy qilinmadi va Database Webhook
  sozlanmadi.
- Production sxemasi/policy’lari, Auth foydalanuvchilari va Storage fayllari
  to‘liq tekshirilmagan. Schema-only dump Docker/Container vositasi
  mavjud bo‘lmagani sabab olinmadi.
- Chrome va Android planshetda ilova debug rejimida ochildi: Chrome’dagi
  local web server `HTTP 200` qaytardi, Android’da `com.example.together`
  `MainActivity` foreground holatida tasdiqlandi. Ikki akkaunt bilan backend
  feature sinovi bajarilmadi.
- Chrome runtime logida Supabase boshlanishi muvaffaqiyatli, lekin `messages`
  Realtime subscription ishlamadi, `mark_messages_as_read` RPC schema cache’da
  topilmadi va Google Maps `InvalidKeyMapError` berdi. Android ilova jarayoni
  foreground’da; uning jarayoniga tegishli Flutter/Android fatal xato
  loglarda topilmadi.

PGlite PostgreSQL SQL/RLS regression tekshiruvi uchun ishlatildi; u Supabase’ning
hosted xizmatlarini to‘liq almashtirmaydi.

## 7. Supabase serverida bajarilgan ishlar

CLI’dagi project list va migration list faqat o‘qish rejimida ishlatildi.
Ulangan ref `nthwhpkeoexepzcvvlki` bilan mos, muhit esa `production` deb
ko‘rsatildi. Baseline migration lokal ro‘yxatda bor, ammo remote migration
maydonida yo‘q. Jadval statistikalarida `pair_invites` (~4),
`pair_requests` (~1), `profiles` (~3), `couples` (~1) va
`couple_members` (~2) taxminiy qatorlar bilan qaytdi; shaxsiy qatorlar
o‘qilmadi. Provider backup ro‘yxatida fizik backup yo‘q va PITR o‘chiq.
Schema-only dump Docker/Container vositasi mavjud bo‘lmagani sabab olinmadi.
`couple-storage-cleanup` deploy qilinmagan; `TOGETHER_WEBHOOK_SECRET` nomi
secret ro‘yxatida yo‘q.

Remote DB reset, migration apply, Auth user yoki Storage object o‘chirish,
Edge Function deploy, secret sozlash va webhook yaratish **bajarilmadi**.
Production ma’lumotlariga ta’sir qiluvchi o‘zgarishlar uchun alohida ruxsat
kerak.

## 8. Flutter frontend bilan moslik

Yangi backend kontrakti Flutter’dagi mavjud Supabase so‘rovlari, RPC, bucket,
path va Realtime ishlatilishi bilan solishtirildi. Flutter kodi o‘zgartirilmadi;
`flutter analyze` va mavjud 5 test muvaffaqiyatli. Bu hosted Supabase yoki
ikki foydalanuvchi qurilmasi orasidagi to‘liq moslikni isbotlamaydi.

“Eslatmalar” hozircha qurilmada `SharedPreferences` orqali saqlanadi; u server
bilan sinxronlanadigan umumiy kundalik emas. Presence va push notification
ushbu baseline’ga kiritilmagan.

## 9. Keyingi qadamlar

1. Production sxemani dump qilib tekshirish uchun Docker/Container vositasini
   sozlang yoki xavfsiz native dump usulini tayyorlang; foydalanuvchi
   qatorlarini ko‘chirmang yoki oshkor qilmang.
2. Provider backup/PITR sozlamasini tekshiring. Backup uchun pullik tanlov
   kerak bo‘lsa, oldindan ruxsat oling.
3. Mavjud production jadvallari va ma’lumotlarini saqlaydigan migratsiya
   tayyorlang; alohida tasdiqsiz reset/apply/deploy qilmang.
4. Migratsiya xavfsiz qo‘llangandan keyin `couple-storage-cleanup` secret’i
   va Database Webhook’ni sozlab, event oqimini tekshiring.
5. Ikki alohida test akkaunt bilan pairing, chat/read receipt, memory,
   location, Storage va mutual disconnect’ni Android/Chrome’da tekshiring.
6. Invite rate limit hamda eski `partner_presence_summary` funksiyasining
   remote’dagi holatini alohida hal qiling.
