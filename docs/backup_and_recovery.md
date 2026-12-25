# Backup va tiklash

## Mavjud lokal nusxalar

`local-backups/` ichida:

- `public_schema_full.sql` — yangi schema snapshot, SHA-256:
  `66AAF7BFE2AAD4CA9B66FE35C20C3F774F441B359F01AB9B970D5EBBC591AE82`.
- `public_schema_backup.sql` — oldingi schema snapshot, SHA-256:
  `9A87A8FD50349E19CB6A333BD6C38F9C5D22F6DD39B1EC3B097B3F28E5E2EB4F`.
- `checksums.csv` — yuqoridagi SHA-256 qiymatlari.

SHA-256 tekshiruvi ushbu ish davomida muvaffaqiyatli yakunlandi. Backup
fayllarini o‘zgartirmang va `local-backups/` ichiga yangi secret saqlamang.

## Muhim cheklov

SQL fayllari `public` schema dump’lari. Ular Auth parollari, `auth.users`
ma’lumotlari, Storage obyektlarining binar fayllari yoki bucket’larni to‘liq
backup qilmaydi. Ular butun loyiha backup’i emas va yangi canonical migration
o‘rnini bosmaydi. `public_schema_full.sql` ichida legacy SQL/policy bo‘lishi
mumkin; uni production’ga to‘g‘ridan-to‘g‘ri tiklamang.

## Joriy production holati

Supabase CLI provider backup ro‘yxatida fizik backup yo‘q, PITR o‘chiq deb
ko‘rsatdi. Production jadvallarida ma’lumot bor. Aggregate jadval
statistikalari ko‘rildi, lekin qatorlarning shaxsiy qiymatlari o‘qilmadi.
Schema-only dump CLI uchun Docker/Container vositasi bo‘lmagani sabab
olinmadi. Demak, lokal SQL fayllari production restore point emas va mavjud
production’ni tiklash imkonini tasdiqlamaydi.

Production reset yoki migration’dan oldin backup yarating va undan
tiklash mumkinligini tasdiqlang. Buning uchun pullik xizmat kerak bo‘lsa,
avval loyiha egasidan ruxsat oling.

## Izolyatsiyalangan Supabase recovery bazasiga tiklash

Avval yangi test project yoki disposable recovery project yarating. Amaldagi
project ustiga restore qilishdan oldin alohida tasdiq oling: quyidagi `DROP
SCHEMA public CASCADE` butun `public` schema ma’lumotlari va obyektlarini
o‘chiradi.

PowerShell’da host va project’ni o‘zingizning recovery project ma’lumotlariga
almashtiring; database paroli `-W` orqali terminalda so‘raladi:

```powershell
$dbHost = '<recovery-db-host>'
$dbName = 'postgres'
$dbUser = 'postgres'
psql -h $dbHost -p 5432 -U $dbUser -d $dbName -W -v ON_ERROR_STOP=1 -c 'DROP SCHEMA public CASCADE;'
psql -h $dbHost -p 5432 -U $dbUser -d $dbName -W -v ON_ERROR_STOP=1 -f 'local-backups\public_schema_full.sql'
```

Supabase’ning `auth` va `storage` managed schema’larini tashlab ketmang va
ularni backup yo‘q holatda qo‘lda o‘chirmang. Agar tiklash `auth.users` yoki
extension dependency sabab to‘xtasa, xatoni yashirmang: SQL dump faqat public
obyektlarni saqlaganini hisobga olib, recovery muhitini Supabase sifatida
yaratib, kerakli extension’larni oldindan yoqing.

Older nusxani tanlash kerak bo‘lsa, ikkinchi buyruqdagi faylni
`local-backups\public_schema_backup.sql` bilan almashtiring. Ikkala dump’ni
bir bazaga ketma-ket tiklamang. Avval disposable bazada schema, function,
RLS policy va foreign key’larni tekshiring; keyin migration’lar orqali yangi
Together backend’ni alohida yarating.

## Hash’ni qayta tekshirish

```powershell
Import-Csv 'local-backups\checksums.csv' | ForEach-Object {
    $actual = (Get-FileHash -Algorithm SHA256 $_.Path).Hash
    if ($actual -ne $_.Hash) { throw "Checksum mos emas: $($_.Path)" }
    Write-Output "OK: $($_.Path)"
}
```
