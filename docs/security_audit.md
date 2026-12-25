# Together Supabase xavfsizlik auditi

> Ushbu audit SQL/RLS sinov natijalari yangi shared diary, presence,
> notification va muhim xabar qo‘shimchalaridan oldingi baseline holatiga tegishli.
> So‘nggi qo‘shimchalarning regression SQL’i yozildi, lekin hozircha
> PostgreSQL/Supabase’da ishga tushirilmagan; ularni tasdiqlangan xavfsiz deb
> hisoblamang.

## Holati

Audit Flutter’dagi real Supabase chaqiruvlari, mavjud migratsiyalar, ikki SQL
backup, local config va yangi baseline asosida bajarildi. Zaxira fayllari
SHA-256 bo‘yicha tekshirildi. Supabase CLI orqali loyiha ref’i hamda migratsiya
tarixi va provider backup ro‘yxati faqat o‘qish rejimida tekshirildi. Remote
jadval statistikasida faqat obyekt nomlari va taxminiy qator sonlari o‘qildi;
foydalanuvchi qatorlarining qiymatlari o‘qilmadi. To‘liq schema-only dump
Docker talab qilgani uchun olinmadi; RLS policy, Auth va Storage kontenti
o‘qilmadi yoki o‘zgartirilmadi.

Yangi baseline va `supabase/tests/test_rls_security.sql` Supabase’ga o‘xshash
`auth`/`storage` schema’lari yaratilgan PGlite embedded PostgreSQL muhitida
ishga tushirildi. Bu SQL/RLS regression testi; haqiqiy Supabase Auth,
Realtime, Storage service yoki ikki Android akkaunti bilan integratsion test
emas.

## Sinov natijalari

| Ssenariy | Natija | Dalil |
|---|---|---|
| Anon private profile/RPC’ga kira olmaydi | O‘tdi | Regression SQL `anon` role bilan ruxsat yo‘qligini tekshiradi. |
| Boshqa juftlik profilini o‘qish | O‘tdi | Begona profil uchun 0 qator; faol sherik profili o‘qiladi. |
| Boshqa juftlik chat/xotirasini o‘qish yoki xotirasini o‘chirish | O‘tdi | RLS 0 qator qaytaradi. |
| Boshqa couple Storage faylini o‘qish/yuklash | O‘tdi | Select 0 qator; begona prefiksga insert rad etiladi. |
| Boshqa foydalanuvchi avatarini o‘qish | O‘tdi | Begona avatar yashirin; faol sherik avatariga ruxsat bor. |
| Bevosita read receipt o‘zgartirish | O‘tdi | `authenticated` uchun jadval UPDATE ruxsati yo‘q. |
| Uchinchining juftlikka a’zo bo‘lishi | O‘tdi | To‘g‘ridan-to‘g‘ri insert rad etiladi; trigger uchinchi a’zoni service role’dan ham rad etadi. |
| Boshqa egasining pairing so‘rovini tasdiqlash/rad etish | O‘tdi | RPC authorization rad etadi/`false` qaytaradi. |
| Boshqa foydalanuvchi joylashuvini to‘g‘ridan-to‘g‘ri o‘zgartirish | O‘tdi | Jadval UPDATE ruxsati yo‘q; o‘z rozilik oqimi muvaffaqiyatli sinovdan o‘tdi. |
| Bir tomonlama disconnect | O‘tdi | Birinchi tasdiq `false`; juftlik faol qoladi. Ikkinchi a’zo tasdiqlagach `disconnecting`. |
| Muddati o‘tgan invite | O‘tdi | `request_pairing` kodni rad etadi. |
| Pairing success | O‘tdi | Invite → request → approval, a’zolar soni aynan 2. |
| Realtime publication SQL | O‘tdi | Embedded DB migration’ni apply qildi. Remote publication state tekshirilmagan. |

## Aniqlangan qoldiq xavflar

| Daraja | Topilma | Holat/chorasi |
|---|---|---|
| 🟠 HIGH | Eski `20261104220000_add_presence_and_last_seen.sql` ichidagi `partner_presence_summary(p_partner_id)` `SECURITY DEFINER` bo‘lib, ixtiyoriy foydalanuvchi ID’siga membership tekshiruvisiz murojaat qiladi. U avval `PUBLIC` execute grant’ini ham olib tashlamagan. | Eski migratsiya `supabase/migrations_archive/` ichida saqlanadi, yangi baseline presence’ni yaratmaydi. Ammo live project’dagi mavjud funksiya va grantlar remote sxema dump’igacha noma’lum. `pg_proc` va `information_schema.routine_privileges` orqali resetdan oldin tekshirish shart. |
| 🟡 MEDIUM | Invite kodlariga per-user urinish limiti yo‘q. Kod 30 bit va 10 daqiqalik bo‘lsa ham, ko‘p autentifikatsiyalangan urinishlar cheklanmaydi. | 6 belgili UI kontraktini saqlash uchun limitni taxminan o‘zgartirmadim. Remote API gateway/Edge rate-limit yoki server-side persistent limiter kerak; hozirgi migration buni hal qilmaydi. |
| 🟡 MEDIUM | Couple Storage cleanup PostgreSQL tranzaksiyasidan tashqarida asinxron. | Couple `disconnecting` holatiga o‘tishi bilan RLS ma’lumotni berishni to‘xtatadi. Webhook/Edge Function sozlanmasa yoki xato qilsa, Storage obyekti qoladi. Deploy va webhook sinovi shart. |
| 🟡 MEDIUM | Frontend xabar/xotira qatorini o‘chirganda Storage `remove()` chaqirmaydi. | Privacy buzilmaydi (bucket private), ammo alohida o‘chirishlarda orphan fayllar qolishi mumkin. Hozirgi UI’ni o‘zgartirish bo‘yicha tasdiq olinmadi. |
| ⚪ LOW | Mahalliy SQL testi Supabase’ning to‘liq managed muhitini taqlid qilmaydi. | Haqiqiy remote migration, Realtime, Storage, Auth va ikki test user bilan e2e test hali bajarilmagan. |

## Masofaviy verifikatsiya talab qilinadi

CLI’dagi faol loyiha ref’i `nthwhpkeoexepzcvvlki` bilan mos va muhit
`production`. Migratsiya tarixida yangi baseline lokalda bor, remote ustunida
yo‘q. Faqat aggregate jadval statistikalarida `pair_invites` (~4),
`pair_requests` (~1), `profiles` (~3), `couples` (~1) va
`couple_members` (~2) qatori ko‘rindi; bular taxminiy sonlar. Demak production
bazada mavjud ma’lumot bor va yangi baseline’ni to‘g‘ridan-to‘g‘ri qo‘llash
xavfsiz deb tasdiqlanmagan. CLI provider backup ro‘yxatida fizik backup yo‘q,
PITR ham o‘chiq deb ko‘rsatdi. To‘liq schema-only dump Docker talab qilgani
uchun bajarilmadi. `couple-storage-cleanup` deploy qilinmagan,
`TOGETHER_WEBHOOK_SECRET` secret nomi mavjud emasligi tasdiqlandi.

Remote DB reset, migration apply, Auth user o‘chirish, Storage object cleanup,
Edge Function deploy va webhook yaratish bajarilmadi.

Remote sxema hamda provider backup’larini avval tekshiring. Destruktiv
amallardan oldin foydalanuvchining alohida tasdig‘i olinmaguncha hech qanday
remote o‘zgarish qilinmaydi. Joriy production’da tiklash nusxasi bo‘lmagani
uchun resetdan oldin ishonchli backup va aniq tasdiq talab qilinadi.
