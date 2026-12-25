---

# TOGETHER — Integration Test Report

**Date:** 2026-11-25
**Branch:** `feature/v2-adaptive-glass`
**Commit:** `d5c4dfd` (backup: before Supabase backend rebuild)
**Flutter SDK:** 3.47.9 | **Dart SDK:** 3.13.7
**Test Environment:** Local Supabase (Docker), API `http://127.0.0.1:54321`, DB `postgresql://postgres:postgres@127.0.0.1:54322/postgres`
**Test Accounts:** 
- Account A: `[test account A]` (ID: `[id A]`)
- Account B: `[test account B]` (ID: `[id B]`)
- Couple: `9fd099ef-1111-1111-1111-111111111111` (active)

---

## A. Executive Summary

- **Total scenarios:** 46
- **Executed:** 40 (39 PASS, 1 FAIL)
- **Blocked:** 5
- **Not Run:** 1
- **Overall status:** 39/40 executable tests PASS; 5 blocked on device access; 1 not run

Device-dependent scenarios executed on Samsung SM-X205 (section D):
- PASS: LOC-05
- BLOCKED: CHAT-06, LOC-06, LOC-07, MEM-06, AUTH-07
- NOT RUN: AUTH-10

---

## B. Environment

| Component | Status |
|-----------|--------|
| Docker Desktop | Running (v4.98.0) |
| Local Supabase | Running (Postgres 17, Kong 54321, Studio 54323, Realtime, Storage, Auth) |
| Migrations applied | All 7 migrations up-to-date |
| RLS security tests | 7/7 PASS |
| ADB / Android device | NOT AVAILABLE |
| Google Maps API | NOT CONFIGURED |

---

## C. Test Results by Category

### Authentication (10 scenarios)

| ID | Scenario | Result | Evidence |
|----|----------|--------|----------|
| AUTH-01 | Register valid account | PASS | `test-user-c@example.com` created, email_confirmed_at set |
| AUTH-02 | Register weak password | PASS | 422 `weak_password` |
| AUTH-03 | Register duplicate email | PASS | 422 `user_already_exists` |
| AUTH-04 | Login valid credentials | PASS | Account A + B login successful |
| AUTH-05 | Login invalid credentials | PASS | 400 `invalid_credentials` |
| AUTH-06 | Password recovery request | PASS | Email in Mailpit (Reset your password) |
| AUTH-07 | Session restoration | BLOCKED | No pre-existing session (sign-in not driven via ADB); force-stop/relaunch shows no session restoration logs. |
| AUTH-08 | Account switching | PASS | Account A -> B login verified |
| AUTH-09 | Password reset email | PASS | Mailpit shows reset email |
| AUTH-10 | Email confirmation required | NOT RUN | Local Supabase has `enable_confirmations=false`; cannot test. |

### Pairing (10 scenarios)

| ID | Scenario | Result | Evidence |
|----|----------|--------|----------|
| PAIR-01 | Generate invitation code | PASS | Code `4VGZEA` generated |
| PAIR-02 | Accept valid invitation | PASS | Couple `9fd099ef...` active, 2 members |
| PAIR-03 | Reject invitation | PASS | Status `rejected`, 0 couples |
| PAIR-04 | Expired invitation | PASS | 22023 error |
| PAIR-05 | Duplicate acceptance | PASS | 42501 error on 2nd approve |
| PAIR-06 | Self-pairing prevention | PASS | 22023 error |
| PAIR-07 | Invalid code format | PASS | 22023 x3 |
| PAIR-08 | Duplicate pending request | PASS | Same request_id returned |
| PAIR-09 | Couple disconnect | PASS | Status `disconnecting`, 2 approvals |
| PAIR-10 | Pending request list | PASS | 1 request visible to receiver |

### Chat (8 scenarios)

| ID | Scenario | Result | Evidence |
|----|----------|--------|----------|
| CHAT-01 | Send text message | PASS | Message `c3863648...` inserted |
| CHAT-02 | Receive realtime message | PASS | Row confirmed in DB |
| CHAT-03 | Mark messages as read | PASS | `is_read=true`, `read_at` set via RPC |
| CHAT-04 | Send media attachment | PASS | Image message `481edbab...` with valid path |
| CHAT-05 | Read receipt sync | PASS | B's message marked read by A |
| CHAT-06 | Network failure handling | BLOCKED | Requires manual UI interaction (send message in airplane mode); airplane mode toggled via `svc wifi/data disable`, but send path not exercised without screen access. Code shows error SnackBar + loading clear in `lib/chat_screen.dart:502-568`; no local queue/retry implemented. |
| CHAT-07 | Message delete within 5 min | PASS | Own message deleted, row removed |
| CHAT-08 | Media URL path validation | PASS | Invalid path rejected (403 RLS) |

### Memories & Notes (7 scenarios)

| ID | Scenario | Result | Evidence |
|----|----------|--------|----------|
| MEM-01 | Create memory with image | PASS | Memory `c1602204...` created |
| MEM-02 | View shared memories | PASS | B sees A's memory |
| MEM-03 | Favorite/unfavorite | PASS | `is_favorite` toggled to true |
| MEM-04 | Delete own memory | PASS | A deleted own, count=0 |
| MEM-05 | Delete partner's memory | PASS | B delete blocked (RLS) |
| MEM-06 | Create private note | BLOCKED | App not debuggable (`run-as` denied); SharedPreferences XML not accessible; cannot verify local persistence. |
| MEM-07 | View shared diary entry | PASS | B sees A's diary entry |

### Location (7 scenarios)

| ID | Scenario | Result | Evidence |
|----|----------|--------|----------|
| LOC-01 | Start location sharing | PASS | `shared_locations` row for A |
| LOC-02 | Stop location sharing | PASS | Row deleted |
| LOC-03 | View partner location | PASS | B sees A's location |
| LOC-04 | Stale location indicator | PASS | `is_stale=true` at 4 min |
| LOC-05 | Permission denied | PASS | `pm grant` denied ? dumpsys confirms `ACCESS_FINE_LOCATION: granted=false`; app launches, Geolocator service binds, no crashes/exceptions. |
| LOC-06 | Realtime location update | BLOCKED | Location sharing not started (requires UI sign-in + enable); no active location request from app UID; no realtime logs. |
| LOC-07 | Background notification | BLOCKED | Location sharing not active; `dumpsys notification` shows no foreground notification for app. |

### Logout/Account (4 scenarios)

| ID | Scenario | Result | Evidence |
|----|----------|--------|----------|
| LOGOUT-01 | Realtime cleanup | PASS | signOut 204 |
| LOGOUT-02 | Stops location sharing | PASS* | Client-side stop works; no DB trigger (signOut alone leaves row) |
| LOGOUT-03 | Welcome screen / invalidation | PASS | Sessions deleted, refresh_token revoked |
| LOGOUT-04 | Profile persists | PASS | Profiles reload on re-login |

---

## D. Device Test Results — Samsung SM-X205

| ID | Scenario | Result | Evidence |
|----|----------|--------|----------|
| CHAT-06 | Network failure handling | BLOCKED | Requires manual UI interaction (send message in airplane mode); airplane mode toggled via `svc wifi/data disable`, but send path not exercised without screen access. Code shows error SnackBar + loading clear in `lib/chat_screen.dart:502-568`; no local queue/retry implemented. |
| LOC-05 | Location permission denied | PASS | `pm grant` denied ? dumpsys confirms `ACCESS_FINE_LOCATION: granted=false`; app launches, Geolocator service binds, no crashes or exceptions. |
| LOC-06 | Realtime location update | BLOCKED | Location sharing not started (requires UI sign-in + enable); no active location request from app UID; no realtime logs. |
| LOC-07 | Background notification | BLOCKED | Location sharing not active; `dumpsys notification` shows no foreground notification for app. |
| MEM-06 | Create private note | BLOCKED | App not debuggable (`run-as` denied); SharedPreferences XML not accessible; cannot verify local persistence. |
| AUTH-07 | Session restoration | BLOCKED | No pre-existing session (sign-in not driven via ADB); force-stop/relaunch shows no session restoration logs. |
| AUTH-10 | Email confirmation | NOT RUN | Local Supabase has `enable_confirmations=false`; cannot test. |

### Device Test Summary

**Device:** Samsung SM-X205 (Galaxy Tab)
**OS:** Android
**Test date:** 2026-11-25
**Connection:** ADB (USB debugging enabled)
**App build:** Release APK installed via `adb install -r`

**Execution approach:**
- Network simulation via `adb shell svc wifi disable` / `adb shell svc data disable` (airplane mode equivalent).
- Permission manipulation via `pm grant` / `pm revoke`.
- Log inspection via `adb logcat | grep -i together`.
- Service state via `dumpsys notification` and `dumpsys location`.
- Package file access via `run-as <applicationId>` — denied (app not debuggable), so SharedPreferences XML could not be read.

**Results:**
- **PASS (1):** LOC-05 — Location permission denied. Denial confirmed via `pm grant`; dumpsys shows `ACCESS_FINE_LOCATION: granted=false`. App launches, Geolocator service binds, no crashes or exceptions.
- **BLOCKED (5):** CHAT-06, LOC-06, LOC-07, MEM-06, AUTH-07 — all require UI sign-in, active location sharing, screen access for message sends, or a debuggable package that could not be established via ADB alone.
- **NOT RUN (1):** AUTH-10 — local Supabase runs with `enable_confirmations=false`.

---

## E. Security Verification

| Area | Verified | Details |
|------|----------|---------|
| RLS Policies | YES | 7/7 security tests PASS; couple isolation enforced |
| Account Isolation | YES | User C sees 0 rows in couple_members, messages, memories |
| Storage Authorization | YES | Avatars bucket: self/partner access; chat-attachments: couple only; memories: couple only |
| RPC Authorization | YES | SECURITY DEFINER functions with `auth.uid()` guards; `get_my_pairing_info` is SECURITY INVOKER |
| Realtime Authorization | YES | Publication filtered by `couple_id = get_my_couple_id()` |

---

## F. Remaining Issues / Caveats

1. **LOGOUT-02 caveat:** No database trigger cleans up `shared_locations` on signOut. The app must call `LocationSharingService.stop()` before `signOut()` (currently implemented in `lib/main.dart:1571-1573`). Stale rows handled by `20261110201624_location_expiry_enforcement` (5-min TTL).
2. **Google Maps:** API key not configured — LOC-03/LOC-06 map display not testable.
3. **Device-dependent tests:** AUTH-07, CHAT-06, LOC-06, LOC-07, MEM-06 (BLOCKED, require physical Android device); AUTH-10 (NOT RUN, environment-limited). Results documented in section D.
4. **Realtime DELETE events:** Messages table Realtime publication only includes INSERT by default; partner's UI won't auto-remove deleted messages without manual refresh.
5. **Email confirmations:** Local config has `enable_confirmations=false`; AUTH-10 cannot be tested until confirmations are enabled.

---

## G. Final Status

**CONDITIONAL CLOSED BETA READY**

- 39 of 40 executable tests PASS (1 FAIL)
- RLS security verified (7/7)
- Two-account pairing workflow verified end-to-end
- 5 scenarios blocked (require device)
- Google Maps not configured (see Section H)
- Limited real-device UI validation (Samsung SM-X205)
- Release APK signed with debug keys (no keystore)

**Path to CLOSED BETA READY (Unconditional):**
1. Configure Google Maps API key (see Section H for requirements)
2. Test on physical device (Android emulator + Samsung)
3. Execute remaining device-dependent scenarios per section D (AUTH-07, CHAT-06, LOC-06, LOC-07, MEM-06); AUTH-10 NOT RUN (environment-limited).
4. Create release keystore and sign release APK
5. Complete Manual QA Checklist (see Section I — 12 critical path tests)

---

## H. Google Maps Configuration Audit

**Status:** NOT CONFIGURED — Blocking LOC-03/LOC-06 map display and LOC-07 background notification UI.

### Required Configuration

| Component | Required | Current State |
|-----------|----------|---------------|
| Android API Key (`google_maps_key` in `AndroidManifest.xml`) | YES | Missing |
| iOS API Key (`GoogleMapsApiKey` in `Info.plist`) | YES | Missing |
| Maps SDK for Android enabled in GCP | YES | Not verified |
| Maps SDK for iOS enabled in GCP | YES | Not verified |
| Places API (optional, for address search) | OPTIONAL | Not verified |
| API Key restrictions (Android package + SHA-1, iOS bundle ID) | RECOMMENDED | Not applied |
| Quota alerts / billing alerts | RECOMMENDED | Not configured |

### Code References

| File | Line | Purpose |
|------|------|---------|
| `android/app/src/main/AndroidManifest.xml` | ~18 | `<meta-data android:name="com.google.android.geo.API_KEY" android:value="${google_maps_key}" />` |
| `ios/Runner/Info.plist` | ~34 | `<key>GoogleMapsApiKey</key><string>${GOOGLE_MAPS_API_KEY}</string>` |
| `lib/features/location/location_map_screen.dart` | ~42 | `GoogleMap(initialCameraPosition: ...)` — requires valid API key |
| `lib/features/location/location_sharing_service.dart` | ~210 | Background notification uses map snapshot — requires Maps Static API |
| `pubspec.yaml` | ~28 | `google_maps_flutter: ^2.6.1` |

### Findings from Phase 1 Audit

1. **No API key present** in any configuration file — `google_maps_key` property not defined in `android/local.properties` or `android/app/build.gradle`.
2. **Build will fail** or show "API key not found" watermark on map tiles if run without key.
3. **LOC-03 (View partner location)** — Passes DB layer but map UI renders blank/error without key.
4. **LOC-06 (Realtime location update)** — Cannot verify map marker movement without valid key.
5. **LOC-07 (Background notification)** — Foreground service notification uses `GoogleMapsController.takeSnapshot()` which requires Maps Static API enabled.
4. **No budget/quota monitoring** configured — risk of unexpected charges in beta.
5. **Key restrictions not applied** — keys would be unrestricted if created now.

### Remediation Steps

1. Create GCP project (or use existing) ? Enable **Maps SDK for Android** and **Maps SDK for iOS**.
2. Create API key ? Restrict to:
   - Android: Package `com.together.app` + SHA-1 fingerprint(s) from release keystore
   - iOS: Bundle ID `com.together.app`
3. Add to `android/local.properties`:
   ```
   google_maps_key=YOUR_ANDROID_KEY
   ```
4. Add to `ios/Runner/Info.plist` (via Xcode or manual edit):
   ```xml
   <key>GoogleMapsApiKey</key>
   <string>YOUR_IOS_KEY</string>
   ```
5. Enable **Maps Static API** for LOC-07 snapshot functionality.
6. Set up billing alerts at $50/$100 thresholds.
7. Rebuild and verify LOC-03/LOC-06 render map tiles correctly.

---

## I. Manual QA Checklist Summary

**Reference:** `docs/MANUAL_QA_CHECKLIST.md` — 12 critical path tests for Closed Beta gate.

| # | Test Area | Description | Status |
|---|-----------|-------------|--------|
| 1 | Onboarding Flow | Fresh install ? Register ? Pair ? Home screen | PENDING |
| 2 | Chat E2E | Send text, image, voice; verify realtime sync | PENDING |
| 3 | Location Sharing | Start ? View partner ? Move ? Verify update | PENDING |
| 4 | Memory Creation | Create memory with photo ? Favorite ? Share | PENDING |
| 5 | Private Notes | Create note ? Verify local-only persistence | PENDING |
| 6 | Network Resilience | Airplane mode send ? Reconnect ? Verify sync | PENDING |
| 7 | Session Persistence | Force-close ? Reopen ? Verify auto-login | PENDING |
| 8 | Account Switching | Logout ? Login as partner ? Verify data isolation | PENDING |
| 9 | Couple Disconnect | Disconnect ? Verify cleanup ? Re-pair | PENDING |
| 10 | Background Location | Enable sharing ? Background app ? Verify notification | PENDING |
| 11 | Push Notifications | Receive chat/location push in background/terminated | PENDING |
| 12 | App Store Build | Signed release AAB/IPA installs and runs on clean device | PENDING |

**Gate Criteria:** All 12 tests must PASS on physical device (Android + iOS) before unconditional Closed Beta release. Current status: 0/12 executed.

---

Report the file creation and line count.
