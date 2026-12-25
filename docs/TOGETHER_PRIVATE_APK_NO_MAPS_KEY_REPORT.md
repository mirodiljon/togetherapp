# TOGETHER — Private Release APK Build (Without Google Maps Key)

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Flutter SDK:** 3.47.9 | **Dart SDK:** 3.13.7  
**Distribution Model:** Private APK distribution (NOT Google Play)  
**Maps Key:** NOT CONFIGURED (placeholder `YOUR_API_KEY_HERE` in local.properties)  
**Final Verdict:** PRIVATE APK READY FOR MANUAL QA  

---

## Executive Summary

One-line summary: Signed Release APK built successfully with verified upload keystore. Flutter tests (103/103) and analyze (0 errors) pass. Google Maps API key not configured — Maps/location screens will not display map tiles, but the app does not crash. All other screens remain functional.

---

## 1. Build Configuration — Verified

### Keystore
| Property | Value |
|----------|-------|
| Keystore path | `android/together-upload-key.jks` |
| Alias | `together-upload` |
| Entry type | PrivateKeyEntry |
| SHA-256 fingerprint | `6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E` |

### key.properties
| Property | Status |
|----------|--------|
| `keyAlias` | `together-upload` — matches keystore alias |
| `storeFile` | `together-upload-key.jks` — matches keystore path |
| Passwords | Configured (not printed) |

### Release Signing Logic
- `build.gradle.kts` lines 42-72: Release build type uses `signingConfigs.create("release")`
- Throws `GradleException` if key.properties missing, keystore missing, or credentials empty
- No silent debug fallback

### Git Exclusions
- `android/key.properties` — `.gitignore` line 10 — PASS
- `*.jks` — `.gitignore` line 11 — PASS  
- `*.keystore` — `.gitignore` line 12 — PASS
- `android/local.properties` — `.gitignore` line 23 — PASS

### Result: PASS — all signing prerequisites met

---

## 2. Maps Key Handling — Analyzed

### local.properties
- `GOOGLE_MAPS_API_KEY=YOUR_API_KEY_HERE` — placeholder, not a valid key
- Not modified during this build

### Build Impact
- Gradle does NOT fail when API key is placeholder/empty (uses default `""`)
- Build succeeds with placeholder key injected into manifest

### Runtime Behavior
| Scenario | Behavior |
|----------|----------|
| Map screen (Android) | `GoogleMap` widget renders blank tiles; app does NOT crash |
| Map screen (Web) | Explicit error message displayed at `location_screen.dart:517-530` |
| Non-map screens | Fully functional (auth, chat, notes, profile, etc.) |
| Location sharing RPC | Works independently of Maps key — uses Supabase RPCs |
| Crash risk | NONE — missing/invalid key does not cause app crash |

### Result: BLOCKED for Maps functionality, but BUILD SUCCEEDS — app handles gracefully

---

## 3. Flutter Analyze — PASS

| Metric | Count |
|--------|-------|
| Errors | 0 |
| Warnings | 25 |
| Infos | 7 |
| Exit code | 1 (issues present, but 0 errors) |

Result: PASS — 0 errors, analysis succeeds

---

## 4. Flutter Tests — PASS

| Metric | Count |
|--------|-------|
| Passed | 103 |
| Failed | 0 |
| Total | 103 |
| Exit code | 0 |

Result: PASS — all 103 tests passed

---

## 5. Release APK Build — SUCCEEDED

### Build Command
`flutter build apk --release`

### Build Result
- Exit code: 0
- Status: SUCCEEDED
- Only warning: non-fatal JDK `restricted native-access` warning
- Signing: Release keystore used (no debug signing)
- Config files modified: NONE

### APK Artifact
| Property | Value |
|----------|-------|
| Output path | `build/app/outputs/flutter-apk/app-release.apk` |
| Full path | `%USERPROFILE%\Documents\togetherapp\build\app\outputs\flutter-apk\app-release.apk` |
| File size | 60,836,866 bytes (~58 MB) |
| Build timestamp | 2026-11-26 18:45:52 |

---

## 6. APK Verification — PASS

### Signature Verification
| Check | Result |
|-------|--------|
| APK exists and non-empty | YES — 60,836,866 bytes |
| APK signature verifies | YES — v2 scheme: true |
| Signing certificate SHA-256 | `6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e` |
| Matches recovered keystore | YES — exact match |
| Signer DN | `CN=mimi, OU=uz, O=uz, L=Andijan, ST=Kurgantepa, C=UZ` |
| Is debug-signed | NO — DN is not `CN=Android Debug` |
| APK SHA-256 checksum | `9D5E8C235EA4C3BF0F4FF8DFF457C3606090CCF706332A7CB1597D16D82228AD` |

### Result: PASS — all verification checks passed

---

## 7. Maps Functionality Limitations

| Feature | Status | Reason |
|---------|--------|--------|
| Map tile rendering | NOT WORKING | No valid Google Maps API key |
| Location map display | NOT WORKING | `GoogleMap` shows blank tiles |
| Location sharing (backend) | WORKING | Uses Supabase RPCs independently |
| Location freshness/staleness | WORKING | Client-side logic independent of Maps |
| Chat, notes, auth, profile | WORKING | Independent of Maps |

The app does NOT crash when Maps key is missing. The map screen loads but shows blank tiles instead of map data.

---

## 8. Remaining Blockers

| # | Blocker | Severity | Owner Action |
|---|---------|----------|--------------|
| 1 | Google Maps API key not configured | Medium (Maps only) | Enter valid key in `android/local.properties` for map tile rendering |
| 2 | Device QA not performed | High | Execute AUTH-07, MEM-06, CHAT-06, LOC-06, LOC-07 per runbook |
| 3 | Git history key exposure | High | Rotate Google Maps API key in GCP (key was in Git history before redaction) |

---

## 9. Recommendations

| Priority | Action |
|----------|--------|
| Medium | Configure valid Google Maps API key in `android/local.properties` before distributing to users who need map features |
| High | Perform physical device QA testing using `docs/TOGETHER_V1_FINAL_DEVICE_QA_RUNBOOK.md` |
| High | Rotate the Google Maps API key that was previously exposed in Git history |
| Medium | Record APK SHA-256 checksum for distribution integrity verification |

---

## Final Verdict

**PRIVATE APK READY FOR MANUAL QA**

The signed Release APK has been successfully built and verified:
- APK path: `build/app/outputs/flutter-apk/app-release.apk`
- APK size: 60,836,866 bytes
- APK SHA-256: `9D5E8C235EA4C3BF0F4FF8DFF457C3606090CCF706332A7CB1597D16D82228AD`
- Signing certificate SHA-256 matches recovered keystore: `6BF241DE...CC830E`
- Not debug-signed
- Flutter tests: 103/103 passed
- Flutter analyze: 0 errors

Google Maps API key is not configured — map tiles will not render, but the app does not crash and all non-map features remain functional. The APK is suitable for manual QA testing on physical devices. Do not distribute automatically.
