# Supabase deploy qo‘llanmasi (Windows PowerShell)

> **2026-yil 25-dekabr:** quyidagi matn noyabrdagi holatni aytadi. Jonli baza
> endi o‘qib chiqilgan va `supabase/migrations/20261105180000_live_baseline.sql`
> faylida yozilgan. Amaldagi tartib: [supabase/README.md](../supabase/README.md).

## Hozirgi production holati

Ulangan loyiha ref’i `nthwhpkeoexepzcvvlki`, muhiti `production`. Baseline
migratsiya lokalda mavjud, lekin remote migratsiya tarixida yo‘q. Faqat
o‘qiladigan jadval statistikasi quyidagi taxminiy qatorlarni ko‘rsatdi:

- `public.pair_invites`: 4
- `public.pair_requests`: 1
- `public.profiles`: 3
- `public.couples`: 1
- `public.couple_members`: 2

Qatorlarning shaxsiy qiymatlari o‘qilmadi. Provider backup ro‘yxatida fizik
backup yo‘q, PITR o‘chiq. Schema-only dump Docker mavjud bo‘lmagani sabab
olinmadi. `couple-storage-cleanup` deploy qilinmagan va
`TOGETHER_WEBHOOK_SECRET` secret nomi mavjud emas.

**Hozir production’ni reset qilmang yoki migratsiyani qo‘llamang.** Mavjud
ma’lumot bor, tiklash nuqtasi yo‘q va baseline `CREATE TABLE` buyruqlaridan
boshlanadi. Avval remote sxemani va tiklash yo‘lini tekshiring. Pullik backup
xizmati kerak bo‘lsa, alohida tasdiq oling. Lokal SQL backup’lari production
Auth yoki Storage fayllarini tiklamaydi.

## 1. CLI va project ref’ni tekshirish

PowerShell’ni repository ildizida oching:

```powershell
Set-Location '%USERPROFILE%\Documents\togetherapp'
supabase --version
$requiredRef = 'nthwhpkeoexepzcvvlki'
$linkedRef = (Get-Content 'supabase\.temp\project-ref' -Raw).Trim()
if ($linkedRef -ne $requiredRef) {
    throw "Kutilmagan Supabase project ref: $linkedRef"
}
supabase projects list
supabase migration list --remote
```

CLI login talab qilsa, `supabase login` ishlating; token yoki database
parolini chatga yubormang. `supabase inspect db table-stats --remote` aggregate
statistikani ko‘rsatadi, lekin to‘liq sxema yoki RLS policy’larni isbotlamaydi.

## 2. Backup va mavjud ma’lumotlarni himoyalash

1. Supabase Dashboard → **Database → Backups** bo‘limida tiklash nuqtasi
   mavjudligini tekshiring va undan tiklash mumkinligini tasdiqlang.
2. Provider backup/PITR bo‘lmasa, production o‘zgarishlarini to‘xtating.
   Backup olish pullik xizmat talab qilsa, avval alohida ruxsat oling.
3. Dashboard → **Authentication → Users** va **Storage → Files** bo‘limlarida
   ro‘yxatni tekshiring; foydalanuvchi yoki fayllarni o‘chirmang.
4. Schema dump’ni xavfsiz saqlab tekshiring va migratsiyani ikki test
   foydalanuvchili vaqtinchalik Supabase project’da sinang.

## 3. Migratsiya usulini tanlash

Production jadvallarining to‘liq sxemasi hozircha o‘qilmagan. Shu sabab yangi
baseline’ni mavjud production’da to‘g‘ridan-to‘g‘ri ishlatmang: undagi
`CREATE TABLE` buyruqlari jadval nomlari bilan to‘qnashishi mumkin.
Production’da reset qilish mumkin emas, chunki backup/PITR va to‘liq sxema
dump’i yo‘q. Avval remote sxemani ko‘rib, mavjud ma’lumotni saqlaydigan
migratsiya tayyorlash yoki disposable test project’da clean baseline sinash
kerak.

Quyidagi reset buyrug‘i ma’lumotlarni o‘chiradi. Uni faqat backup’i
tekshirilgan disposable/test project’da va alohida tasdiqdan keyin ishlating:

```powershell
supabase db reset --remote=<test-project-ref> --yes
```

`supabase/migrations_archive/` ichidagi eski migratsiyalarni qo‘lda qayta
qo‘llamang.

## 4. Disconnect cleanup Edge Function

Worker’ni faqat migratsiya, RLS policy, Storage bucket va RPC’lar remote’da
tekshirilgandan keyin deploy qiling. Hozir production’da worker deploy
qilinmagan; webhook secret va Database Webhook ham sozlanmagan.

Bir martalik secret’ni PowerShell’da yarating; qiymatini console, chat yoki
repository’ga chiqarmang:

```powershell
$bytes = New-Object byte[] 32
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($bytes)
$env:TOGETHER_WEBHOOK_SECRET = [Convert]::ToBase64String($bytes)
$rng.Dispose()
supabase secrets set "TOGETHER_WEBHOOK_SECRET=$env:TOGETHER_WEBHOOK_SECRET" --project-ref <project-ref>
supabase functions deploy couple-storage-cleanup --project-ref <project-ref> --use-api
```

Secret qiymatini Supabase Dashboard → **Database → Webhooks** sahifasida yangi
webhook yaratishda ishlating:

- Jadval: `public.couples`
- Hodisa: `UPDATE`
- Manzil: `https://<project-ref>.supabase.co/functions/v1/couple-storage-cleanup`
- Header: `Authorization: Bearer <TOGETHER_WEBHOOK_SECRET>`
- Body’da standart `record` va `old_record` maydonlari bo‘lishi kerak.

Sozlagach, vaqtinchalik environment qiymatini tozalang:

```powershell
Remove-Item Env:\TOGETHER_WEBHOOK_SECRET
```

Webhook asinxron ishlaydi. Worker xato bersa, Edge Function va webhook
loglarini ko‘rib, ruxsat bilan tegishli hodisani qayta yuboring. `service_role`
kalitini faqat Edge runtime’da saqlang; Flutter ilovasiga kiritmang.

## 5. Migratsiya va siyosatlarni tekshirish

Migratsiyadan keyin:

```powershell
supabase migration list --remote
```

Supabase Dashboard → **SQL Editor** ichida faqat o‘qiydigan so‘rovlarni bajaring:

```sql
select schemaname, tablename
from pg_catalog.pg_publication_tables
where pubname = 'supabase_realtime'
  and schemaname = 'public'
  and tablename in ('messages', 'memories', 'shared_locations')
order by tablename;

select tablename, policyname, roles, cmd
from pg_catalog.pg_policies
where schemaname in ('public', 'storage')
order by schemaname, tablename, policyname;

select id, name, public, file_size_limit, allowed_mime_types
from storage.buckets
where id in ('avatars', 'chat-attachments', 'memories')
order by id;
```

Kutilgan holat: Realtime’da kerakli uch jadval; uchala bucket `public=false`;
ilova jadvallarida RLS; eski permissive policy’lar yo‘q. Natijalarni amalda
tekshirmasdan sozlama muvaffaqiyatli deb hisoblamang.

## 6. Flutter integratsiya sinovi

Ikki alohida test akkaunt bilan ro‘yxatdan o‘tish/kirish, avatar yuklash,
invite → request → approval, chat/read receipt, chat image/video,
muhim xabarni belgilash/olib tashlash, shared diary create/edit/delete,
presence heartbeat va eskirish, foreground bildirishnoma, memory/favorite,
location start/update/stop va mutual disconnect’ni tekshiring. Notification
mark-read faqat oluvchi akkauntdan ishlashini ham tasdiqlang. Disconnect’dan
keyin chat, diary, notifications, memories, location va Storage object’lari
o‘qilmasligini tekshiring. Android offline/reconnect, permission revoke va
Chrome geolocation holatlarini ham sinang. Push provider qo‘shilmaguncha
fon rejimida notification kelishini kutmang.

Lokal RLS regression SQL’ni disposable migration qilingan PostgreSQL/Supabase
test database’da bajaring:

```powershell
psql -h <test-db-host> -p 5432 -U postgres -d postgres -W -v ON_ERROR_STOP=1 -f 'supabase\tests\test_rls_security.sql'
```

`-W` parolni terminalda so‘raydi; uni buyruqqa yoki chatga yozmang. Test
fixture’lari `ROLLBACK` bilan bekor qilinadi.
