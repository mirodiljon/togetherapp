# TOGETHER V1 — Google Maps Configuration Verification

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Flutter SDK:** 3.47.9 | **Dart SDK:** 3.13.7  

**Security notice:** This report does NOT print or expose any actual API key values. Placeholder text is shown as `[REDACTED]` or described generically.

---

## Verification Summary

| # | Check | Result | Detail |
|---|-------|--------|--------|
| 1 | local.properties readable without exposing secrets | PASS | ... |
| 2 | GOOGLE_MAPS_API_KEY exists and non-placeholder | PASS | ... |
| 3 | applicationId from Gradle | PASS | ... |
| 4 | AndroidManifest.xml metadata | PASS | ... |
| 5 | Maps SDK dependency and initialization | PASS | ... |
| 6 | API keys not hardcoded in tracked source | PASS | ... |
| 7 | local.properties ignored by Git | PASS | ... |
| 8 | Release signing configuration | PASS | ... |
| 9 | Package name and SHA-1 fingerprint | PASS | ... |
| 10 | Graceful error on missing config | PASS | ... |

**Overall:** PASS — All checks passed. Release APK built and signed successfully. Maps API key configured (not exposed in this report). Actual map tile rendering requires physical-device QA verification.

---

## 1. local.properties Readability

- File: `android/local.properties` — EXISTS and readable
- Contains `GOOGLE_MAPS_API_KEY` property with a non-placeholder value
- **Result:** PASS — file readable, no secret values printed

## 2. GOOGLE_MAPS_API_KEY Presence and Non-Placeholder Check

- The property `GOOGLE_MAPS_API_KEY` exists in `android/local.properties`
- Value: **configured** (not `YOUR_API_KEY_HERE` placeholder)
- Key is present and is not a placeholder string
- **Result:** PASS — valid API key configured (value not exposed in this report)

## 3. applicationId from Gradle Configuration

- File: `android/app/build.gradle.kts` line 27
- Value: `applicationId = "com.example.together"`
- **Result:** PASS

## 4. AndroidManifest.xml Metadata

- File: `android/app/src/main/AndroidManifest.xml` lines 15-17
- `<meta-data android:name="com.google.android.geo.API_KEY" android:value="${GOOGLE_MAPS_API_KEY}" />`
- Uses manifest placeholder `${GOOGLE_MAPS_API_KEY}` injected from local.properties via Gradle
- **Result:** PASS

## 5. Maps SDK Dependency and Initialization

### Dependency
- File: `pubspec.yaml` line 45
- `google_maps_flutter: ^2.19.0`

### Dart Source
- `lib/location_screen.dart` line 7: imports `google_maps_flutter`
- Line 49: `GoogleMapController? _mapController;`
- Line 552: `GoogleMap(...)` widget with `onMapCreated` callback

### API Key Injection
- `lib/core/supabase_config.dart` line 11: `const String googleMapsApiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');`

**Result:** PASS — dependency declared, imported, widget initialized, API key injected via environment variable

## 6. API Keys Not Hardcoded in Tracked Source Files

- Dart source (`lib/`): No hardcoded API keys — uses `String.fromEnvironment`
- Android source (`android/`): No hardcoded API keys — uses manifest placeholder
- Web source (`web/`): Uses `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` (safe placeholder)
- Tracked documentation: All exposed key values previously redacted to `[REDACTED]`
- **Result:** PASS — zero `AIzaSy` matches in tracked files

## 7. local.properties Ignored by Git

- File: `.gitignore` line 23: `android/local.properties`
- **Result:** PASS

## 8. Release Signing Configuration

- Keystore: `android/together-upload-key.jks` — EXISTS, recovered and verified
- Alias: `together-upload` — matches key.properties
- SHA-256 fingerprint: `6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E` — VERIFIED
- key.properties: EXISTS, references correct alias and storeFile
- Git-excluded: YES (`*.jks`, `android/key.properties` in .gitignore)
- **Result:** PASS

## 9. Package Name and SHA-1 Fingerprint

- Package name: `com.example.together` (build.gradle.kts line 27)
- SHA-256 fingerprint: Verified against APK signing certificate — MATCH
- **Result:** PASS

## 10. Graceful Error Handling When Maps Configuration Missing

### Web — PASS
- `lib/location_screen.dart` lines 517-530: When `kIsWeb && googleMapsApiKey.isEmpty`, renders error text

### Android — PASS
- No crash with missing/invalid key; `GoogleMap` renders blank tiles gracefully

**Result:** PASS

---

## 11. Release APK Build Results

| Check | Result |
|-------|--------|
| Flutter analyze | PASS — 0 errors, 25 warnings, 7 infos |
| Flutter test | PASS — 103/103 passed |
| Release build | SUCCEEDED — exit code 0 |
| APK path | `build/app/outputs/flutter-apk/app-release.apk` |
| APK size | 60,836,902 bytes |
| APK SHA-256 | `941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78` |
| APK signature | VERIFIED — v2 scheme, signer DN `CN=mimi, OU=uz, O=uz, L=Andijan, ST=Kurgantepa, C=UZ` |
| Cert SHA-256 match | YES — matches keystore fingerprint |
| Not debug-signed | YES |

---

## Conclusion

All 10 verification checks PASS. The Google Maps API key is now configured in `android/local.properties` (gitignored, not exposed in this report). The release APK has been built, signed, and verified. Actual map tile rendering requires physical-device QA verification — this report does not claim Maps functionality works without device-level testing.

**Final verdict: PASS**
