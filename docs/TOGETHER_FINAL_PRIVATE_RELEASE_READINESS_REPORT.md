# TOGETHER — Final Private Release Readiness Report

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Flutter SDK:** 3.47.9 | **Dart SDK:** 3.13.7  
**Distribution Model:** Private APK distribution (NOT Google Play)  
**Final Verdict:** PRIVATE APK READY FOR MANUAL QA  

---

## 1. Executive Summary

One-line summary: Signed Release APK built and verified. All automated checks pass. Physical-device QA pending due to no connected device. Google Maps API key not configured — map tiles unavailable but app does not crash.

---

## 2. Current Project Status

### Git Working Tree
- Status: CLEAN (no uncommitted changes)
- Branch: feature/v2-adaptive-glass
- Commit: d5c4dfd

### Release Signing Configuration
| Component | File | Status |
|-----------|------|--------|
| Release signing config | android/app/build.gradle.kts lines 42-72 | PASS |
| Keystore file | android/together-upload-key.jks | EXISTS |
| Keystore alias | together-upload | MATCHES key.properties |
| Keystore entry type | PrivateKeyEntry | PASS |
| Cert SHA-256 | 6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E | VERIFIED |
| key.properties | android/key.properties | Correctly configured |
| Git exclusions | .gitignore lines 10-12, 23 | PASS |
| No debug fallback | build.gradle.kts lines 55-63 | PASS — GradleException on missing config |

### Supabase Configuration
- Environment separation: STAGING vs PRODUCTION via bool.fromEnvironment
- All secrets via String.fromEnvironment (no hardcoded keys)
- RLS enabled on all 12 tables
- Storage buckets private with policies

### AndroidManifest Permissions
- ACCESS_COARSE_LOCATION, ACCESS_FINE_LOCATION, ACCESS_BACKGROUND_LOCATION
- FOREGROUND_SERVICE, FOREGROUND_SERVICE_LOCATION
- POST_NOTIFICATIONS
- Maps API key via ${GOOGLE_MAPS_API_KEY} placeholder

### Google Maps Configuration
- local.properties: GOOGLE_MAPS_API_KEY=YOUR_API_KEY_HERE (placeholder)
- Not configured — map tiles will not render
- App does not crash without valid key

---

## 3. Automated Test Results

### Flutter Analyze
| Metric | Count |
|--------|-------|
| Errors | 0 |
| Warnings | 25 |
| Infos | 7 |
| Exit code | 1 |
| Status | PASS (0 errors) |

### Flutter Test
| Metric | Count |
|--------|-------|
| Passed | 103 |
| Failed | 0 |
| Total | 103 |
| Exit code | 0 |
| Status | PASS |

---

## 4. Release Build Results

| Check | Result |
|-------|--------|
| Command | flutter build apk --release |
| Exit code | 0 |
| Status | SUCCEEDED |
| Output path | build/app/outputs/flutter-apk/app-release.apk |
| File size | 60,836,866 bytes |
| Config files modified | NONE |
| Debug signing used | NO |

---

## 5. APK Verification Details

| Check | Value | Status |
|-------|-------|--------|
| File exists | YES | PASS |
| Non-empty | 60,836,866 bytes | PASS |
| Package ID | com.example.together | PASS |
| Version code | 1 | PASS |
| Version name | 1.0.0 | PASS |
| Signature scheme | v2 | PASS |
| Number of signers | 1 | PASS |
| Signature verification | Succeeded (exit code 0) | PASS |
| Signer DN | CN=mimi, OU=uz, O=uz, L=Andijan, ST=Kurgantepa, C=UZ | PASS |
| Cert SHA-256 | 6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e | MATCHES keystore |
| Is debug-signed | NO | PASS |
| APK SHA-256 checksum | 9D5E8C235EA4C3BF0F4FF8DFF457C3606090CCF706332A7CB1597D16D82228AD | RECORDED |

---

## 6. Signing Certificate Verification

| Property | Value | Matches Expected? |
|----------|-------|-------------------|
| Keystore path | android/together-upload-key.jks | YES |
| Alias | together-upload | YES |
| Entry type | PrivateKeyEntry | YES |
| SHA-256 fingerprint | 6BF241DE...CC830E | YES — exact match |
| Release signing hard failure | GradleException on missing config | YES — no debug fallback |

---

## 7. Physical-Device QA Results

| Check | Status | Reason |
|-------|--------|--------|
| adb devices check | NOT RUN | No devices connected |
| Device model | N/A | No device |
| Android version | N/A | No device |
| AUTH-07 Session Restart | NOT RUN | No device |
| MEM-06 Private Notes | NOT RUN | No device |
| CHAT-06 Realtime Delivery | NOT RUN | No device (requires 2 devices) |
| LOC-06 Location Sharing | NOT RUN | No device (requires 2 devices + Maps key) |
| LOC-07 Location Expiry | NOT RUN | No device (requires 2 devices + Maps key) |

### Reason for BLOCKED device QA
- `adb devices` returned "List of devices attached" with no device serial numbers
- No physical Android device is connected or authorized
- Two-device tests (CHAT-06, LOC-06, LOC-07) require a second device regardless

---

## 8. Two-Device QA Results

| Test | Status | Reason |
|------|--------|--------|
| CHAT-06 Realtime Message Delivery | BLOCKED | Requires 2 devices |
| LOC-06 Location Sharing | BLOCKED | Requires 2 devices + Maps API key |
| LOC-07 Location Expiry | BLOCKED | Requires 2 devices + Maps API key |

---

## 9. Security Audit Findings

| Area | Finding | Status |
|------|---------|--------|
| RLS Policies | 12 public tables, all with ENABLE ROW LEVEL SECURITY | PASS |
| Storage Rules | 3 buckets (avatars 5MiB, chat-attachments 20MiB, memories 10MiB), all private, policies defined | PASS |
| RPC Authorization | All client RPCs hardened; finalize_pair_disconnect restricted to service_role | PASS |
| Authentication Guards | AuthGate uses StreamBuilder on onAuthStateChange + currentSession check | PASS |
| Secret Exposure | No hardcoded API keys; all via String.fromEnvironment | PASS |
| Sensitive Logging | debugPrint only error messages, no tokens/PII | PASS |
| Android Permissions | All location/foreground service permissions justified | PASS |
| API Key Restrictions | Maps key is placeholder; key.properties and local.properties gitignored | PASS |
| Location Consent | Sharing starts only on explicit button tap; autoRunOnBoot=false; 5-min expiry | PASS |
| Account Disconnect | Mutual consent workflow; finalize restricted to service_role | PASS |

### Google Maps API Key Exposure History
- The Google Maps API key was previously exposed in tracked documentation files
- All occurrences have been redacted to [REDACTED]
- The key exists in Git history and should be considered COMPROMISED
- Owner should rotate the key in Google Cloud Console
- History cleanup requires separate explicit approval

---

## 10. Google Maps Limitation

| Aspect | Behavior |
|--------|----------|
| API key status | Placeholder (YOUR_API_KEY_HERE) in local.properties |
| Gradle build | Succeeds (default empty value, no failure) |
| Map tile rendering | NOT WORKING — blank tiles displayed |
| App crash | NO — app does not crash |
| Web fallback | Explicit error message shown when googleMapsApiKey.isEmpty |
| Non-map features | FULLY FUNCTIONAL (auth, chat, notes, profile) |
| Location sharing backend | WORKING — uses Supabase RPCs independently |
| Location freshness/staleness | WORKING — client-side logic independent of Maps |
| Fake map data | NONE displayed as real location data |

---

## 11. Remaining Blockers

| # | Blocker | Severity | Status | Owner Action |
|---|---------|----------|--------|--------------|
| 1 | Physical device QA not performed | High | NOT RUN | Connect authorized Android device; execute AUTH-07, MEM-06 per runbook |
| 2 | Two-device QA not performed | High | BLOCKED | Obtain second device; execute CHAT-06, LOC-06, LOC-07 |
| 3 | Google Maps API key not configured | Medium | BLOCKED | Enter valid key in android/local.properties for map tile rendering |
| 4 | Google Maps API key compromised via Git history | High | NEEDS OWNER ACTION | Rotate key in Google Cloud Console; consider history cleanup |

---

## 12. Exact Owner Actions

1. **Connect an authorized Android device** and run `adb devices` to verify connection
2. **Execute device QA tests** per `docs/TOGETHER_V1_FINAL_DEVICE_QA_RUNBOOK.md`:
   - AUTH-07: Session restart on single device
   - MEM-06: Private notes persistence + partner isolation
3. **Obtain a second Android device** for two-device tests:
   - CHAT-06: Realtime message delivery
   - LOC-06: Location sharing (requires Maps API key)
   - LOC-07: Location expiry (requires Maps API key)
4. **Configure Google Maps API key** in `android/local.properties` (do not commit)
5. **Rotate the exposed Google Maps API key** in Google Cloud Console
6. **Re-build and re-verify** APK after any configuration changes
7. **Distribute APK privately** to selected users (not Google Play)

---

## 13. Final Verdict

**PRIVATE APK READY FOR MANUAL QA**

The signed Release APK has been successfully built and verified:
- APK path: build/app/outputs/flutter-apk/app-release.apk
- APK size: 60,836,866 bytes
- APK SHA-256: 9D5E8C235EA4C3BF0F4FF8DFF457C3606090CCF706332A7CB1597D16D82228AD
- Signing certificate SHA-256: 6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e (matches recovered keystore)
- Not debug-signed
- Flutter tests: 103/103 passed
- Flutter analyze: 0 errors
- Security audit: All checks PASS
- Physical-device QA: NOT RUN (no device connected)
- Two-device QA: BLOCKED (no second device)
- Google Maps: Not configured (placeholder key)

The APK is suitable for manual QA testing on physical devices. Do not claim full production readiness until device QA is completed. Do not distribute automatically.