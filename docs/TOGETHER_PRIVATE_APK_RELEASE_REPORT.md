# TOGETHER — Private APK Distribution Release Report

**Date:** 2026-11-26  
**Branch:** eature/v2-adaptive-glass  
**Commit:** d5c4dfd  
**Flutter SDK:** 3.47.9 | **Dart SDK:** 3.13.7  
**Distribution Model:** Private APK distribution (NOT Google Play)  
**Final Verdict:** BLOCKED  

---

## Executive Summary

One-line summary: Release APK cannot be built because the upload keystore 	ogether-upload-key.jks is missing and the Google Maps API key is a placeholder. Code analysis and tests pass, but signing prerequisites are unmet.

---

## 1. Release Signing Configuration — Inspected

### Configuration Files

| File | Status | Notes |
|------|--------|-------|
| ndroid/app/build.gradle.kts | PASS | Release signing fully configured (lines 42-72) |
| ndroid/key.properties | EXISTS | References alias 	ogether-upload, storeFile 	ogether-upload-key.jks |

### Release Signing Logic (build.gradle.kts lines 42-72)

- Release build type uses signingConfigs.create("release") with storeFile, keyAlias, storePassword, keyPassword from key.properties
- Throws GradleException if key.properties is missing (line 55-57)
- Throws GradleException if keystore file not found at resolved path (line 58-60)
- Throws GradleException if keyAlias, storePassword, or keyPassword are empty (line 61-63)
- **No silent fallback to debug signing** — build fails hard if signing is misconfigured

### key.properties Reference Verification (no passwords printed)

| Property | Value | Correct? |
|----------|-------|----------|
| keyAlias | 	ogether-upload | YES |
| storeFile | 	ogether-upload-key.jks | YES |
| storePassword | Configured (not printed) | YES |
| keyPassword | Configured (not printed) | YES |

### Result: PASS — configuration is correct, but keystore file is missing

---

## 2. Keystore Recovery — BLOCKED

### Search Results

| Location | Searched | Result |
|----------|----------|--------|
| %USERPROFILE%\Documents\togetherapp | **/*.jks, **/*.keystore | NOT FOUND |
| %USERPROFILE%\Documents | **/*.jks, **/*.keystore, **/*together-upload* | NOT FOUND |
| %USERPROFILE% | **/*.jks, **/*.keystore, **/*together-upload* | NOT FOUND |
| %USERPROFILE%\Desktop | **/*.jks | NOT FOUND |
| %USERPROFILE%\Downloads | **/*.jks | NOT FOUND |
| %USERPROFILE%\OneDrive\* | **/*.jks | DIRECTORY NOT FOUND |
| Project backup subdirectories | **/backup*/**/*.jks | NOT FOUND |

### Keystore File Status

- Expected path: ndroid/together-upload-key.jks
- File exists: NO
- Cannot verify alias 	ogether-upload without the keystore
- Cannot compute SHA-256 certificate fingerprint
- Prior documented fingerprint 6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E cannot be verified

### Result: BLOCKED — owner must locate or recreate the keystore from backup

### Exact PowerShell Command for Owner

The owner must run this command to create a new upload keystore (do NOT run automatically):

`powershell
keytool -genkeypair -alias together-upload -keyalg RSA -keysize 2048 -validity 10000 -keystore android/together-upload-key.jks -storetype PKCS12
`

After running, the owner must:
1. Set the store password and key password interactively
2. Update ndroid/key.properties with the same passwords
3. Record the SHA-256 fingerprint for Google Maps API key restrictions
4. **Do not commit the keystore or key.properties to Git** (both are gitignored)

---

## 3. Git Exclusion Verification — PASS

### .gitignore Entries

| Line | Pattern | Purpose |
|------|---------|---------|
| 10 | ndroid/key.properties | Exclude signing password file |
| 11 | *.jks | Exclude all keystore files |
| 12 | *.keystore | Exclude all keystore files |
| 23 | ndroid/local.properties | Exclude local build configuration (Maps API key) |

### Verification

- ndroid/key.properties is gitignored ✓
- *.jks is gitignored ✓ (covers 	ogether-upload-key.jks)
- *.keystore is gitignored ✓
- ndroid/local.properties is gitignored ✓
- No keystore or secrets are tracked in Git ✓

### Result: PASS — all secret files are properly excluded from version control

---

## 4. No Silent Debug Signing Fallback — PASS

### Evidence from build.gradle.kts

- Line 55-57: GradleException thrown if key.properties missing
- Line 58-60: GradleException thrown if keystore file not found
- Line 61-63: GradleException thrown if keyAlias/storePassword/keyPassword empty
- No signingConfig assignment for debug build type that could leak into release
- Release build will fail with a clear error message, not silently use debug signing

### Result: PASS — release builds cannot silently fall back to debug signing

---

## 5. Google Maps Configuration — BLOCKED

### local.properties Status

- File: ndroid/local.properties — EXISTS and readable
- GOOGLE_MAPS_API_KEY property: present but value is YOUR_API_KEY_HERE (placeholder)
- Not a valid API key — Maps functionality will not work in release builds

### Configuration Wiring (all structurally correct)

| Component | File | Status |
|-----------|------|--------|
| Manifest metadata | AndroidManifest.xml:15-17 | PASS — com.google.android.geo.API_KEY = ${GOOGLE_MAPS_API_KEY} |
| Manifest placeholder | uild.gradle.kts:32-33 | PASS — reads from local.properties |
| pubspec dependency | pubspec.yaml:45 | PASS — google_maps_flutter: ^2.19.0 |
| Dart import | lib/location_screen.dart:7 | PASS |
| Dart env var | lib/core/supabase_config.dart:11 | PASS |
| Web placeholder | web/index.html:22 | PASS — __GOOGLE_MAPS_API_KEY_PLACEHOLDER__ |

### Result: BLOCKED — placeholder API key, owner must enter rotated key in local.properties

---

## 6. Flutter Static Analysis — PASS

| Metric | Count | Threshold | Status |
|--------|-------|-----------|--------|
| Errors | 0 | 0 | PASS |
| Warnings | 25 | non-blocking | INFO |
| Infos | 7 | non-blocking | INFO |

- Result: lutter analyze succeeds with 0 errors
- Warnings/infos are non-blocking (unused imports, style issues)

---

## 7. Flutter Unit Tests — PASS

| Metric | Count | Status |
|--------|-------|--------|
| Passed | 103 | PASS |
| Failed | 0 | PASS |
| Total | 103 | PASS |

- Result: lutter test — all 103 tests passed
- No Supabase connection tests (6 widget/unit tests only)

---

## 8. Release APK Build — NOT RUN

### Prerequisites Check

| Prerequisite | Status | Blocks Build? |
|--------------|--------|---------------|
| Keystore file exists | BLOCKED — not found | YES |
| Valid Maps API key | BLOCKED — placeholder | YES (Maps functionality) |
| Flutter analyze passes | PASS | NO |
| Flutter tests pass | PASS | NO |

### Build Command

lutter build apk --release was **NOT executed** because:
1. Keystore ndroid/together-upload-key.jks is missing → Gradle will throw GradleException
2. Maps API key is placeholder → Maps will not function in the built APK

Per safety rules: do not build a release APK without valid signing and Maps configuration.

### Result: NOT RUN — blocked by missing keystore and placeholder Maps key

---

## 9. APK Signature Verification — NOT RUN

No APK was built, so no signature verification possible.

| Check | Status |
|-------|--------|
| Release APK exists | NOT RUN |
| APK signature valid | NOT RUN |
| Signing certificate matches keystore | NOT RUN |
| APK is not debug-signed | NOT RUN |
| SHA-256 checksum recorded | NOT RUN |

---

## 10. Output Path (Expected)

When build succeeds:
- Path: uild/app/outputs/flutter-apk/app-release.apk
- File size: TBD
- Format: Signed Release APK

---

## 11. Unresolved Blockers

| # | Blocker | Severity | Owner Action |
|---|---------|----------|--------------|
| 1 | 	ogether-upload-key.jks not found | Critical | Locate from backup/CI/another machine, or run the keytool command above to create one |
| 2 | GOOGLE_MAPS_API_KEY is placeholder in local.properties | Critical | Enter rotated Google Maps API key locally (do not commit) |
| 3 | Release APK not built | Critical | Build only after blockers 1 and 2 are resolved |
| 4 | APK signature and SHA-256 not recorded | Critical | Verify after successful build |

---

## 12. Recommendations

| Priority | Action |
|----------|--------|
| Critical | Locate 	ogether-upload-key.jks from backups, or run the keytool PowerShell command to create a new upload keystore |
| Critical | Enter rotated Google Maps API key in ndroid/local.properties |
| Critical | Run lutter build apk --release after blockers resolved |
| Critical | Verify APK signature with pksigner or jarsigner -verify |
| Critical | Calculate and record SHA-256 checksum of the built APK |
| High | Distribute the APK privately to selected users (not Google Play) |

---

## Final Verdict

**BLOCKED**

The private APK release cannot be prepared because two critical prerequisites are unmet:
1. The upload keystore 	ogether-upload-key.jks is missing — release signing will fail with GradleException
2. The Google Maps API key is a placeholder — Maps functionality will not work

Code quality is verified (0 analyze errors, 103/103 tests pass), and signing configuration is structurally correct. However, without the actual keystore file and a valid API key, no signed release APK can be produced.

**Do not claim PRIVATE APK READY.**
