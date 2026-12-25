# TOGETHER Loyihasi — Tahlil va Xatolar/Kamchiliklar Hisoboti

**Sana:** 2026-11-27  
**Filial:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Loyiha:** `%USERPROFILE%\Documents\togetherapp`  
**Platforma:** Flutter / Dart / Android  

---

## 1. Boshqaruv Xulosa (Executive Summary)

Brief one-line summary in Uzbek: Loyiha qurilmasida jismoniy Flutter xatolari yo'q, lekin xavfsizlik, sozlashuvchi-qo'llanma, kodning kattaligi va QA testlarining yirik qismi bo'shida jiddiy kamchiliklar mavjud. Hech narsa o'zgarmadi — faqat tahlil qilindi va hisobot tayyorlandi.

---

## 2. Flutter Analyze Natijalari

| Tekshiruv | Natija | Izoh |
|-----------|--------|------|
| `flutter analyze` | 0 xatolar | `flutter_analyze_output.txt` faylida "No issues found!" deb yozilgan |
| Oldingi natija | 25 ogohlantirish, 7 ma'lumot | Avvalgi ishlar bilan bog'liq |

**Tahlil:** Analyze xatolar topmadi, lekin bu faqat statik tekshiruv. Kodning ichidagi mantik xatolar, xavfsizlik xavflari va UI/QA kamchiliklarini topolmaydi.

---

## 3. Kod Kamchiliklari (Code Issues)

### 3.1 Kattal Fayllar (Large Files)

| Fayl | Qatorlar | Kamchilik |
|------|----------|-----------|
| `lib/main.dart` | 2070 | Juda kattal fayl, quvurli (monolith), ustunlab bermoq qiyin |
| `lib/location_screen.dart` | 853 | Juda kattal, har xil funksiyalarni birlashtiradi |
| `lib/notes_screen.dart` | 920 | Juda kattal, qayta ishlatiladigan qismlar ayirilmagan |

**Tavsiya:** Kattal fayllarni kichikroq modullar bo'lish kerak (masalan: `home_screen.dart`, `chat_controller.dart`).

### 3.2 Qayta Ishatilmagan / Ko'p Ishtirok Qilish

- `main.dart` faylida `supabase = Supabase.instance.client` global o'zgaruvchi sifatida ishlatilmoqda — bu test yozishni qiyilatiradi va state managementni murujat qiladi.
- `location_screen.dart` va `notes_screen.dart` da ko'p biznes mantikasi UI qatlamida yashir — bu "thin controller, fat view" ya'ni teskari_pattern.

### 3.3 Hardcoded Qiymatlar

| O'rn | Qiymat | Kamchilik |
|------|--------|-----------|
| `lib/core/supabase_config.dart` | Supabase URL hardcoded | Staging va production URL'lar kod ichida yozilgan |
| `android/app/build.gradle.kts` | `applicationId = "com.example.together"` | Standart Flutter nomi, ishlatishda o'zgartirilishi kerak |

---

## 4. Xavfsizlik Kamchiliklari (Security Issues)

### 4.1 Google Maps API Kaliti — Ochiq Qolgan (EXPOSED)

| Joy | Holat | Xavf |
|-----|-------|------|
| `android/local.properties` | `GOOGLE_MAPS_API_KEY=[REDACTED]` | Kalit yerda mavjud, lekin `.gitignore` bilan himoyalangan |
| Git tarixi | 6 commit'da `AIzaSy` topildi: `8374cc3`, `a1be2c2`, `68437e9`, `7d93426`, `0ebf6cc`, `c56cb78` | **Jiddiy xavf** — kalit tarixidan o'chirilmagan, kompromit qilingan deb hisaqlanishi kerak |
| `web/index.html` | `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` | Xavfsiz (o'rinbosuvchi) |
| `AndroidManifest.xml` | `${GOOGLE_MAPS_API_KEY}` | Xavfsiz (manifest o'rinbosuvchisi) |

**Natija:** Kalit **kompromit qilingan** — uni qayta yaratish (rotate) kerak. Git tarixini qayta yozish mumkin emas (qoida).

### 4.2 Kalit Parollari (key.properties)

| Fayl | Mazmun | Xavf |
|------|--------|------|
| `android/key.properties` | `keyPassword=[REDACTED]`, `storePassword=[REDACTED]` | Parol ochiq ko'rinishda, `.gitignore` bilan himoyalangan lekin yerda mavjud |

### 4.3 Supabase Konfiguratsiyasi

- Supabase URL'lar `lib/core/supabase_config.dart` da kod ichida yozilgan.
- Barcha kalitlar `String.fromEnvironment` orqali olinadi — bu yirik manfiy xatolar emas, lekin staging va production URL'lar kod ichida mavjud.

### 4.4 RLS (Row Level Security)

- Barcha 12 jadvalda RLS yoqilgan.
- RPC funksiyalari xavfsiz (`service_role` faqat kerakli joylarda).
- Joylashuv jarayoni 5 daqiqa muddatli (`expires_at`).

---

## 5. Sozlashuvchi-Qo'llanma Kamchiliklari (Configuration Issues)

### 5.1 Android Sozlamalari

| Fayl | Muammo | Holat |
|------|--------|-------|
| `android/local.properties` | `flutter.buildMode=release` | Faqat release rejimida ishlaydi, debug uchun o'zgartirish kerak bo'ladi |
| `android/local.properties` | `GOOGLE_MAPS_API_KEY` mavjud (haqiqiy kalit) | Gitga kiritilmagan, lekin yerda saqlangan |
| `android/key.properties` | Parollar ochiq | Gitga kiritilmagan |
| `AndroidManifest.xml` | `com.google.android.geo.API_KEY` = `${GOOGLE_MAPS_API_KEY}` | To'g'ri sozlangan |

### 5.2 Ilova Nomi (Package ID)

- `applicationId = "com.example.together"` — bu Flutter-ning standart ismi. Ishlatishda o'zgartirilishi tavsiya etiladi.

### 5.3 Qayta Yashirish (Keystore)

- `android/together-upload-key.jks` mavjud, tekshirilgan.
- Alias: `together-upload`
- SHA-256: `6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E`

---

## 6. QA (Test) Kamchiliklari

### 6.1 Jismoniy Qurilma QA (Device QA)

| Test | Holat | Sabab |
|------|-------|-------|
| AUTH-07 Sessiya qayta ishlasinmi | Kismiy | Qurilma ulangan lekin ekran holati ko'rilmadi (Flutter widgets uiautomator'da ko'rinmaydi) |
| MEM-06 Shaxsiy eslatmalar | YANGI QILINMAGAN | Ekranga kirish mumkin emas (ko'rinish yo'q) |
| CHAT-06 Realtime xabar | BLOKLANGAN | Ikkinchi qurilma kerak |
| LOC-06 Joylashuv ulashish | BLOKLANGAN | Ikkinchi qurilma + Maps kalit kerak |
| LOC-07 Joylashuv muddati | BLOKLANGAN | Ikkinchi qurilma + Maps kalit kerak |

### 6.2 ADB Ulanishi

- Hozircha qurilma ulangan emas (`adb devices -l` bo'sh).
- Avval Samsung SM-X205 (serial: [device serial]) ulangan edi.

### 6.3 Har Qanday Qurilma QA Topilmagan

| Qadam | Holat |
|-------|-------|
| Ilova o'rnatildi | Ha (avvalgi sessiyada) |
| Sertifikat mos keldi | Ha |
| Xabar yetkazilish (CHAT-06) | Bloklangan |
| Harita ko'rinishi (LOC-06) | Bloklangan |

---

## 7. Git Tarixi Xavfi

| Muammo | Tafsilot | Holat |
|--------|----------|-------|
| `AIzaSy` kalit 6 commit'da | `8374cc3`, `a1be2c2`, `68437e9`, `7d93426`, `0ebf6cc`, `c56cb78` | **FAIL** — kalit tarixidan o'chirilmagan |
| Git tarixini qayta yozish | Mumkin emas (qoida) | — |
| Force-push | Mumkin emas (qoida) | — |

**Tavsiya:** Kalitni Google Cloud Console'da qayta yaratish kerak, eski kalitni be yoqarish kerak. Git tarixini tozalash alohida ruxsat bilan qilinishi kerak.

---

## 8. Umumiy Kamchiliklar Jadvali

| Kategoriya | Muammo | Vorislik (Severity) | Holat |
|------------|--------|---------------------|-------|
| Xavfsizlik | Google Maps kalit tarixidan ochiq | Yirik | BLOKLANGAN (kalit qaytarilishi kerak) |
| Xavfsizlik | `key.properties` da parollar ochiq | O'rta | Yerda mavjud, gitga kiritilmagan |
| Kod | `main.dart` 2070 qator | Kam | Refactoring kerak |
| Kod | `location_screen.dart` 853 qator | Kam | Refactoring kerak |
| Kod | `notes_screen.dart` 920 qator | Kam | Refactoring kerak |
| Sozlash | `com.example.together` nomi | Kam | Yangilanishi kerak |
| QA | Bitta qurilma testlari ko'rilmagan | Yirik | Qayta tekshirish kerak |
| QA | Ikkinchi qurilma yo'q | Yirik | Bloklangan |
| QA | Harita ko'rinishi tekshirilmagan | O'rta | Qurilma tekshirilishi kerak |
| Sozlash | Supabase URL kod ichida | Kam | ENV orqali qilish kerak |

---

## 9. Hech Narsa O'zgarmadi

- Kod fayllari o'zgarmadi.
- Migratsiyalar o'zgarmadi.
- Git tarixi qayta yozilmadi.
- Commit/push qilinmadi.
- Keystore qayta yaratilmadi.
- API kaliti o'zgarmadi.

---

## 10. Tavsiya Qilingan Qadamlar (Owner uchun)

| # | Qadam | Sabab |
|---|-------|-------|
| 1 | Samsung SM-X205'ni ulash, USB debugging yoqish | QA uchun qurilma kerak |
| 2 | `adb devices -l` orqali ulanishni tekshirish | Qurilma aniqlanishi kerak |
| 3 | MQA-01 dan MQA-21 gacha testlarni bajarish | Ekran darajasida test |
| 4 | Eski Google Maps kalitni be yoqarish | Xavfsizlik |
| 5 | Yangi kalitni `android/local.properties` ga yozish | Harita ishlashi uchun |
| 6 | Ikkinchi qurilma oling | CHAT-06, LOC-06, LOC-07 uchun |
| 7 | Git tarixini tozalash (alohida ruxsat bilan) | Kalitni tarixtan olib tashlash |
| 8 | Ilova nomini o'zgartirish (`com.example.together` dan) | Production uchun |

---

## 11. Boshqaruv Xulosa (Verdict)

**HOLAT: QISMIYYAN TEKSHIRILGAN (PARTIALLY VERIFIED)**

- Kod qurilmasida **jismoniy Flutter xatolari yo'q**.
- APK **yaratildi, imzolangan va tekshirildi**.
- Ilova **Samsung SM-X205'da o'rnatildi va ishlagan**.
- Lekin **ekran darajasida QA to'liq qilinmagan** (Flutter widgetlarni ko'rib bo'lmadi).
- **Ikkinchi qurilma yo'q** — realtime xabar va joylashuv testlari bloklangan.
- **Google Maps kalit tarixidan ochiq** — qaytarilishi kerak.

**Ishlatishga berilmaydi (NOT READY FOR PRODUCTION)** — barcha QA testlari bajarilguncha va kalit qaytarilguncha.

---

**Hisobat tayyorlandi. Hech narsa o'zgarmadi, faqat tahlil qilindi.**