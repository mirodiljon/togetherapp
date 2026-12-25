# Together 💜

Ikki o‘zaro bog‘langan inson uchun maxfiy mobil ilova.

Together Flutter’da yaratilmoqda. Ilova shaxsiy muloqot, birgalikdagi xotiralar
va rozilikka asoslangan joylashuv ulashishni ko‘zda tutadi.

## Loyiha haqida

- **Platforma:** avvalo Android
- **Framework:** Flutter
- **Til:** Dart
- **Backend:** Supabase
- **Ma’lumotlar bazasi:** PostgreSQL
- **Autentifikatsiya:** Supabase Auth
- **Realtime:** Supabase Realtime
- **Fayl saqlash:** Supabase Storage
- **Interfeys tili:** o‘zbekcha va inglizcha (profil/Welcome ekranida tanlanadi)
- **Mavzular:** yorug‘ va qorong‘i
- **Boshlang‘ich budjet:** $0

## Hozirgi imkoniyatlar

- Email va parol orqali ro‘yxatdan o‘tish/kirish
- Taklif kodi bilan ikki kishilik juftlash
- Maxfiy realtime chat va o‘qilganlik belgisi
- Maxfiy rasm/video ulashish
- Juftlik uchun realtime umumiy kundalik; avvalgi shaxsiy eslatmalar qurilmada
  alohida saqlanadi
- Chat xabarlarini ikki tomon ham muhim deb belgilashi
- Juftingizning oxirgi online faolligini ko‘rsatish (75 soniyalik heartbeat)
- Ilova ochiq paytdagi yangi xabar va kundalik yozuvlari uchun ichki
  bildirishnomalar
- Joylashuvni foydalanuvchining aniq roziligi bilan ulashish
- Eskirgan joylashuvni alohida ko‘rsatish
- Android’da joylashuv ulashilayotganda doimiy bildirishnoma
- O‘zbekcha interfeys, yorug‘/qorong‘i mavzu va asosiy bo‘limlar orasida
  navigatsiya
- O‘zbekcha/inglizcha tilni tanlash va qurilmada saqlash
- Qurilmada saqlanadigan shaxsiy qaydlar

Fon rejimidagi push bildirishnomalar (FCM/APNs) hali yo‘q; hozirgi bildirishnoma
oqimi ilova ochiq paytdagi Realtime va UI bilan cheklangan. Presence taxminiy:
ilova to‘satdan to‘xtasa yoki aloqa uzilsa, holat 75 soniyadan keyin offline
deb qaraladi.

## Dizayn

- Asosiy rang: `#8B78D6`
- Yorug‘ fon: `#F8F7FC`
- Qorong‘i fon: `#14131B`
- Yorug‘ sirt: `#FFFFFF`
- Qorong‘i sirt: `#211F2B`
- Shrift: Inter
- Uslub: Soft Lavender

## Maxfiylik va xavfsizlik

- Maxfiy jadval ma’lumotlari uchun Supabase Row Level Security (RLS)
- Parollar ochiq matnda saqlanmaydi
- `service_role` kaliti mobil ilovaga kiritilmaydi
- Joylashuv faqat ochiq rozilik bilan ulashiladi
- Har bir foydalanuvchi o‘z joylashuv ulashishini to‘xtata oladi
- Yashirin kuzatuv yo‘q
- Fon rejimida joylashuv faqat Android’ning “Allow all the time” ruxsati
  berilgandan keyin ishlaydi
- Ikki daqiqadan eski koordinata LIVE deb ko‘rsatilmaydi
- Qurilma o‘chsa, internet uzilsa, ilova majburan to‘xtatilsa yoki ruxsat
  bekor qilinsa, yangilanishlar to‘xtashi mumkin

## Joylashuv va backend sozlamalari

Kanonik yangi backend sxemasi
`supabase/migrations/20261105160000_together_backend_baseline.sql` faylida.
Arxivlangan migratsiyalar yoki eski qo‘lda bajariladigan SQL skriptlarini
qo‘llamang. Joylashuvni ulashish foydalanuvchi tomonidan aniq boshlanadi va
istalgan payt to‘xtatilishi mumkin. Android ko‘rinadigan foreground service’dan
foydalanadi; web’da ulashish faqat sahifa ochiq va ruxsat mavjud paytda davom
etadi.

Production Supabase loyihasida baseline hali qo‘llanmagan va mavjud ma’lumot
bor. Hozir provider backup/PITR ham yo‘q; remote sxemani dump qilish ham
Docker vositasi bo‘lmagani sabab amalga oshmadi. Backup va sxema
tasdiqlanmaguncha production reset/migration qilmang. Bosqichlar
[deploy qo‘llanmasida](docs/deployment_guide.md) berilgan.

Xotiralar private Supabase Storage bucket’da saqlanadi. Ilova ommaviy URL emas,
xususiy fayl yo‘lini saqlaydi va qisqa muddatli signed URL oladi. “Eslatmalar”
bo‘limi `SharedPreferences` ichida qoladi; u umumiy kundalik bilan
sinxronlanmaydi.

Juftlikni uzish uchun ikkala foydalanuvchining alohida tasdig‘i kerak.
Storage fayllarini ham tozalash uchun `couple-storage-cleanup` Edge Function
va Database Webhook deploy/sozlanishi shart; aks holda xususiy fayllar
saqlanib qolishi mumkin.

Xarita Google Maps’dan foydalanadi. Google Maps Platform’da Android uchun
**Maps SDK for Android**, web uchun **Maps JavaScript API** yoqilib, API key’lar
ilova imzosi va ruxsat etilgan web manzillar bilan cheklanishi kerak.

- Android: `GOOGLE_MAPS_API_KEY=your-key` ni `android/local.properties` ga
  qo‘shing.
- Web: `web/index.html` ichidagi `YOUR_GOOGLE_MAPS_API_KEY` qiymatini
  almashtirib, ilovani
  `--dart-define=GOOGLE_MAPS_API_KEY=your-key` bilan ishga tushiring.

Google Maps Platform billing hisobini talab qiladi. Oylik bepul foydalanish
chegarasi bo‘lishi mumkin, ammo undan oshgan xarajat olinadi. Yoqishdan oldin
joriy narxlarni tekshirib, budjet ogohlantirishlarini sozlang. API key
bo‘lmasa ilova quriladi, lekin xarita qatlamlari ko‘rinmaydi.

Planshetda USB debugging’ni yoqib `flutter run -d <device-id>` buyrug‘ini
ishlating. Chrome’da quyidagi buyruqdan foydalaning; web geolocation uchun
HTTPS yoki localhost kerak:

```powershell
flutter run -d chrome --dart-define=GOOGLE_MAPS_API_KEY=your-key
```

## Ishlab chiqish holati

- **Holati:** ishlab chiqilmoqda
- **Maqsad:** Android MVP
- **Sinov foydalanuvchilari:** 2
- **Budjet:** $0

## Boshlash

Flutter bog‘liqliklarini o‘rnating:

```bash
flutter pub get
```

Ilovani ishga tushiring:

```bash
flutter run
```

Testlarni bajaring:

```bash
flutter test
```

## Ishlash tamoyillari

- Bosqichma-bosqich ishlash
- Mavjud xatti-harakatlarni saqlash
- Keyingi imkoniyatga o‘tishdan oldin test qilish
- Maxfiylik va xavfsizlikni ustun qo‘yish
- Tasdiqsiz pullik xizmat qo‘shmaslik
- Kodni tushunarli va qo‘llab-quvvatlashga qulay saqlash

---

**Together — masofa bo‘lsa ham birga. 💜**