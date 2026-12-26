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

- Email va parol orqali ro‘yxatdan o‘tish/kirish; parolni Sozlamalardan
  o‘zgartirish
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
- Ikkovingiz bitta xaritada (OpenStreetMap, kalitsiz va bepul) va oradagi
  masofa
- Eskirgan joylashuvni alohida ko‘rsatish
- Android’da joylashuv ulashilayotganda doimiy bildirishnoma
- Joylashuv har safar ko‘pi bilan 1 soatga ulashiladi, keyin o‘zi to‘xtaydi
- O‘zbekcha va inglizcha interfeys; yorug‘, qorong‘i yoki telefon sozlamasiga
  mos mavzu
- Qurilmada saqlanadigan shaxsiy qaydlar

Quyidagilarni har kim o‘z telefonida **Sozlamalar > Imkoniyatlar** bo‘limidan
o‘chirib yoki yoqib qo‘ya oladi. Ular bazaga yangi fayllar qo‘yilgandan keyin
ko‘rinadi (`supabase/README.md`ga qarang):

- Kun savoli: har kuni ikkalangizga bitta savol. Juftingizning javobi siz ham
  yozganingizdan keyin ochiladi, buni bazaning o‘zi nazorat qiladi
- Muhim sanalar: tug‘ilgan kun, yillik va boshqa kunlargacha necha kun qolgani
- “Seni o‘yladim”: bir bosishda juftingizning telefoni yurak urgandek titraydi
- Orzular ro‘yxati: birga qilmoqchi bo‘lgan ishlaringiz. Ikkovingiz ham
  qo‘shasiz, tahrirlaysiz va bajarilganini belgilaysiz
- Ovozli xabar: suhbatda mikrofonni bosib yoziladi, eng ko‘pi 2 daqiqa. Bir
  daqiqasi taxminan 240 KB, fayl faqat ikkalangizga ochiq
- Ilova yopiq paytdagi bildirishnoma: Android taxminan har 15 daqiqada bazadan
  faqat yangiliklar sonini so‘raydi, telefon uzoq tegilmasa kamroq. Xabar matni
  va ismlar bildirishnomada ko‘rinmaydi. Boshida o‘chiq turadi
- Bosh ekran vidjeti: necha kundan beri birgasiz va oxirgi xotira surati.
  Suratni alohida o‘chirsa bo‘ladi. Bunga bazaga yangi fayl kerak emas
- Shisha panel: pastki panel sahifa ustida suzib turadi, orqasi undan bukilib
  ko‘rinadi, tanlangan bo‘limdagi pufakcha barmoqqa ergashadi. Telefon buni
  ravon chiza olmasa, ilova o‘zi soddaroq ko‘rinishga o‘tadi. O‘chirilsa yoki
  telefonda yuqori kontrast yoqilgan bo‘lsa, panel oddiy bo‘ladi

Bir zumda keladigan push bildirishnoma (FCM) hali yo‘q, u bepul Firebase
loyihasini talab qiladi. Presence taxminiy:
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
- Joylashuv “Ilova ishlatilayotganda” ruxsati bilan ishlaydi; “Doim ruxsat
  berish” so‘ralmaydi
- Ikki daqiqadan eski koordinata LIVE deb ko‘rsatilmaydi
- Qurilma o‘chsa, internet uzilsa, ilova majburan to‘xtatilsa yoki ruxsat
  bekor qilinsa, yangilanishlar to‘xtashi mumkin

## Joylashuv va backend sozlamalari

Baza sxemasi, uning testlari va jonli loyihaga qo‘llash tartibi
[supabase/README.md](supabase/README.md) faylida. Arxivlangan migratsiyalar yoki
eski qo‘lda bajariladigan SQL skriptlarini qo‘llamang.

Jonli bazada haqiqiy ma’lumot bor: uni reset qilmang. Ilovaga kerak bo‘lgan
hamma fayl 2026-yil 26-dekabrda jonli bazaga qo‘yilgan.

Joylashuvni ulashishni foydalanuvchining o‘zi boshlaydi va istalgan payt
to‘xtata oladi. Android’da ulashish davomida doimiy bildirishnoma ko‘rinadi;
web’da ulashish faqat sahifa ochiq paytda davom etadi.

Baza manzili kodda, ochiq (publishable) kaliti esa yig‘ish paytida beriladi:

```bash
flutter run --dart-define=PRODUCTION_SUPABASE_KEY=<publishable kalit>
```

Xotiralar private Supabase Storage bucket’da saqlanadi. Ilova ommaviy URL emas,
xususiy fayl yo‘lini saqlaydi va qisqa muddatli signed URL oladi. “Eslatmalar”
bo‘limi `SharedPreferences` ichida qoladi; u umumiy kundalik bilan
sinxronlanmaydi.

Juftlikni uzish uchun ikkala foydalanuvchining alohida tasdig‘i kerak.
Shundan keyin har kim eski juftlikni o‘z telefonida alohida yopadi: ilova uning
o‘zi yuborgan fayllarini o‘chiradi va u yana juftlasha oladi. Suhbat, xotiralar
va kundalik ikkinchi odam ham yopganda butunlay o‘chadi. Buning uchun serverda
`20261226110000_leave_ended_pair.sql` bo‘lishi kerak. Tartibi
[supabase/README.md](supabase/README.md) faylida.

Xarita OpenStreetMap’dan olinadi: kalit, billing hisobi va to‘lov kerak emas.
Uning serverini ko‘ngillilar yuritadi, shuning uchun ilova o‘z nomini aytadi,
yuklangan joylarni telefonda saqlaydi, bir vaqtda ko‘pi bilan ikkita rasm
yuklaydi va xaritada “© OpenStreetMap contributors” yozuvini ko‘rsatadi. Bu
yozuvni olib tashlamang. Xarita ochiq paytda o‘sha serverga IP manzil va
xaritaning qaysi joyi ko‘rilayotgani boradi, ism va akkaunt bormaydi.

Boshqa server kerak bo‘lsa, kodni o‘zgartirmasdan ko‘rsatiladi:

| `--dart-define` | Nima uchun |
| --- | --- |
| `SUPABASE_URL`, `PRODUCTION_SUPABASE_KEY` | Baza boshqa serverga ko‘chirilganda |
| `MAP_TILE_URL` | Xarita boshqa serverdan olinganda, masalan `https://example.com/{z}/{x}/{y}.png` |

Joylashuv yuborilayotganda telefon har 20 soniyada tekshiradi. Bir joyda
turgan telefon bir daqiqadan keyin sun’iy yo‘ldoshni o‘chirib, faqat Wi-Fi va
aloqa minoralari bo‘yicha qaraydi. Joy o‘zgarsa, aniq o‘lchashga qaytadi.

Planshetda USB debugging’ni yoqib `flutter run -d <device-id>` buyrug‘ini
ishlating. Chrome’da `flutter run -d chrome` yetarli, joylashuv uchun HTTPS
yoki localhost kerak.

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

Baza testlari (faqat PostgreSQL kerak, jonli bazaga ulanmaydi):

```bash
bash supabase/tests/local/run_local.sh
```

Butun ilovani ikki odam bo‘lib shu kompyuterdagi Supabase’da sinash
[supabase/README.md](supabase/README.md) faylida yozilgan (`server_test/`).

## Brauzer varianti

iPhone’dagi Safari yoki kompyuterdagi brauzer uchun:

```bash
flutter build web --release --no-web-resources-cdn --base-href /togetherapp/ \
  --dart-define=PRODUCTION_SUPABASE_KEY=<publishable kalit>
```

`build/web` ichidagi fayllar HTTPS manzilga qo‘yiladi, `--base-href` o‘sha
manzilning oxiri. Brauzerda ilova yopiq paytdagi bildirishnoma, vidjet va
tebranish yo‘q, joylashuv faqat sahifa ochiq turganda ulashiladi.

## Sinov APK’si

`claude/` bilan boshlanadigan tarmoqqa har bir push’da GitHub Actions kodni
tekshiradi va sinov APK’sini yig‘adi (`.github/workflows/android-apk.yml`). Commit
matnida `[test-release]` bo‘lsa, APK shu repository’ning sinov versiyalariga
(pre-release) ham qo‘yiladi.

Shu paytda ilovaning ikkinchi nusxasi, “Together 2” ham yig‘iladi
(`together-2-test-*.apk`). U birinchisi bilan yonma-yon o‘rnatiladi, shunda
juftlikning ikki tomonini bitta telefonda sinasa bo‘ladi. O‘zingiz yig‘ish uchun:
`flutter build apk --release -P secondCopy=true`.

Sinov APK’si boshqa kalit bilan imzolangan. Telefonda boshqa joyda yig‘ilgan
Together bo‘lsa, avval uni o‘chiring.

## Ishlash tamoyillari

- Bosqichma-bosqich ishlash
- Mavjud xatti-harakatlarni saqlash
- Keyingi imkoniyatga o‘tishdan oldin test qilish
- Maxfiylik va xavfsizlikni ustun qo‘yish
- Tasdiqsiz pullik xizmat qo‘shmaslik
- Kodni tushunarli va qo‘llab-quvvatlashga qulay saqlash

---

**Together — masofa bo‘lsa ham birga. 💜**