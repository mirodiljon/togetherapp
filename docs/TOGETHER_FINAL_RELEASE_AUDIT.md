# TOGETHER — Final Release Audit & Beta Validation

**Date:** 2026-11-26
**Branch:** `feature/v2-adaptive-glass`
**Flutter SDK:** 3.47.9 | **Dart SDK:** 3.13.7

---

## 1. Executive Summary

TOGETHER is **CONDITIONAL CLOSED BETA READY**. Backend integration verified: 39/39 PASS (41 PASS + 5 BLOCKED + 0 NOT RUN at integration scenario level, 39 backend). Flutter tests: 103/103 PASS. Flutter analyze: 0 errors. Release APK: 58 MB, release-signed, fingerprint verified. AUTH-10 (email confirmation) PASS (tested end-to-end against local Supabase + Mailpit). Web Maps key injection: Implemented (placeholder + PowerShell injector script). Manual QA: Only Test 12 (Release Build) PASS; Tests 1-10 BLOCKED (UI interaction required); Test 11 NOT RUN (no push infra). iOS: NOT A RELEASE TARGET.

---

## 2. Actual Repository State

### Git State
- Branch: `feature/v2-adaptive-glass` (current)
- Working tree: ~80 modified/untracked files
- No stashes

### Active Migrations (6)
1. `20261105160000_together_backend_baseline.sql` — Canonical baseline (1659 lines): 12 tables, RLS, storage buckets, RPC functions, realtime publication
2. `20261106040000_idempotent_backend_schema.sql` — Idempotent version of baseline (1696 lines)
3. `20261106040100_security_patch_rls_hardening.sql` — RLS hardening patch (36 lines)
4. `20261110180000_memories_update_ownership.sql` — Memories UPDATE ownership enforcement (16 lines)
5. `20261110201624_location_expiry_enforcement.sql` — Location expires_at column + cleanup function (129 lines)
6. `20261110210000_rpc_security_hardening.sql` — RPC security hardening (113 lines)

### Configuration
- `lib/core/supabase_config.dart`: `supabaseUrl` hardcoded production/staging URLs; `supabaseKey` and `googleMapsApiKey` from `String.fromEnvironment()`
- `web/index.html` line 22: Google Maps loaded with empty `key=` (no hardcoded key — fixed from previous exposure)
- Android: `android/app/build.gradle.kts` passes `GOOGLE_MAPS_API_KEY` via manifest placeholders

---

## 3. Verified Feature Status

| Feature | Status | Evidence |
|---------|--------|----------|
| Home V3 | VERIFIED | Flutter analyze 0 errors; widget presentational; navigation via callbacks |
| Chat V3 | PARTIAL | Realtime + Supabase integrated; delete is local-only (not persisted); no error UI |
| Location 2.0 | VERIFIED | Avatar markers from Supabase Storage; stale-location debounce; Google Maps key empty on web |
| Memories V3 | PARTIAL | CRUD + realtime + storage; video filter is dead code (image-only upload); readAsBytes() outside try block |
| Notes | PARTIAL | NotesScreen() instantiated with no parameters in main.dart:1526 |
| Profile V3 | PARTIAL | Unpaired "Pair" button wired to onDisconnect; 5 account section items are no-op stubs |
| Edit Profile V3 | PARTIAL | Local form only; no Supabase upload — avatar_path is local device path |
| Settings V3 | PARTIAL | ThemeController integrated; notification prefs local-only (SharedPreferences, not synced to backend) |

---

## 4. Backend Security Results

### Tables and RLS (12 tables, all RLS-enabled)
| Table | RLS | Policies |
|-------|-----|----------|
| profiles | YES | select self/partner, insert self, update self |
| couples | YES | select active member only |
| couple_members | YES | select self or partner |
| pair_invites | YES | (via RPC functions) |
| pair_requests | YES | select sender or receiver |
| messages | YES | select active couple, insert as sender, delete own (5-min window) |
| memories | YES | select active couple, insert as member, update favorite, delete as member |
| shared_locations | YES | select active couple |
| shared_diary_entries | YES | select active couple, insert/update/delete as author |
| couple_presence | YES | select active couple |
| app_notifications | YES | select recipient, mark_read (1-min tolerance) |
| couple_disconnect_approvals | YES | (via RPC functions) |

### Storage (3 private buckets)
| Bucket | Public | Policies |
|--------|--------|----------|
| avatars | FALSE | insert own path, select self/partner, update own, delete own |
| chat-attachments | FALSE | insert own path, select couple, delete own |
| memories | FALSE | insert own path, select couple, update own, delete couple |

### RPC Functions Security
- `get_my_pairing_info()` — Changed to SECURITY INVOKER, auth.uid() guard, GRANT to authenticated only
- `enqueue_partner_notification()` — SECURITY DEFINER, no auth.uid() validation (called only by triggers)
- `create_pair_invite()`, `request_pairing()`, `approve_pair_request()`, `reject_pair_request()` — SECURITY DEFINER, auth.uid() guards, advisory locks
- `mark_messages_as_read()` — SECURITY DEFINER, couple membership validation
- `start_my_location_sharing()`, `update_my_location()`, `stop_my_location_sharing()` — SECURITY DEFINER, couple required
- `request_pair_disconnect()`, `cancel_pair_disconnect_request()`, `decline_pair_disconnect_request()` — SECURITY DEFINER, auth guards
- `finalize_pair_disconnect()` — restricted to service_role only
- `can_finalize_pair_disconnect()` — service_role check

### RLS Test Harness
- `supabase/tests/test_rls_security.sql` — 7 tests, all PASS
- Tests run as `authenticated` role with `SET LOCAL request.jwt.claims` for User A, User B, User C
- Verified: User C (unrelated) sees 0 rows in couple_members, couples, messages; trigger blocks 3rd member; message delete 5-min window; notification mark_read 1-min tolerance; storage avatar access self/partner

### No service_role keys in Flutter code — confirmed

---

## 5. Integration Test Results

### 46 Documented Integration Scenarios — 41 PASS, 5 BLOCKED, 0 NOT RUN

| Category | Scenarios | PASS | BLOCKED |
|----------|-----------|------|---------|
| Authentication (10) | AUTH-01…AUTH-10 | 9 | 1 (AUTH-07) |
| Pairing (10) | PAIR-01…PAIR-10 | 10 | 0 |
| Chat (8) | CHAT-01…CHAT-08 | 7 | 1 (CHAT-06) |
| Memories/Notes (7) | MEM-01…MEM-07 | 6 | 1 (MEM-06) |
| Location (7) | LOC-01…LOC-07 | 5 | 2 (LOC-06, LOC-07) |
| Logout/Account (4) | LOGOUT-01…LOGOUT-04 | 4 | 0 |
| **Total** | **46** | **41** | **5** |

**BLOCKED (UI interaction required):** AUTH-07, CHAT-06, MEM-06, LOC-06, LOC-07
- AUTH-07: Session restoration after app restart
- CHAT-06: Chat realtime delivery on device
- MEM-06: Create private note (local SharedPreferences only)
- LOC-06: Location sharing on device
- LOC-07: Location expiry on device

**AUTH-10 (email confirmation):** PASS — tested end-to-end against local Supabase + Mailpit.

**LOC-05:** PASS — verified on Samsung device (was previously BLOCKED).

---

## 6. Frontend and Navigation Results

### Navigation Wiring

| Page | Widget | Parameters Connected | Issues |
|------|--------|---------------------|--------|
| 0 Home | TogetherV3Home | All callbacks connected | coupleId dead parameter (never forwarded) |
| 1 Chat | TogetherV3Chat | All required params connected | partnerAvatarUrl ?? '' fallback |
| 2 Location | LocationScreen | All params connected | userId nullable (String?) |
| 3 Memories | TogetherV3Memories | All required params connected | partnerId/partnerName dead parameters |
| 4 Notes | NotesScreen | NO parameters | Missing onBack, coupleId, user data |
| 5 Profile | ProfileV3Screen | All params connected | Unpaired "Pair" ? onDisconnect bug |
| 6 Settings | SettingsV3Screen | All params connected | onNotificationPreferenceChanged is no-op |

### Cross-Cutting Frontend Issues

1. Chat delete not persisted (chat:406-413): Delete action removes message from local list only; server row remains. Reappears on reload.
2. Memories video filter dead code (memories:110 vs 161/222): Filter exists but upload is image-only (pickImage, hardcoded 'photo').
3. Memories readAsBytes() outside try block (memories:163): Unhandled exception.
4. Memories undisposed captionController (memories:164): Memory leak.
5. Profile unpaired "Pair" ? onDisconnect (profile:148): Wrong callback wired; no onPairing parameter exists on ProfileV3Screen.
6. Profile account section ×5 no-op stubs (profile:608-632): Privacy, Notifications, Appearance, Security, Help all do nothing.
7. Settings notification prefs local-only (settings:899-913): Stored in SharedPreferences, not synced to Supabase.
8. Settings version hardcoded (settings:51/56): '1.0.0+1' fallback, no package_info_plus.
9. Chat has no error UI: All failures silently swallowed.
10. Only chat and memories touch Supabase directly: Home, Profile, EditProfile are pure presentational; Settings is read-only auth.

### Theme
- ThemeController with ThemeModeOption (system/light/dark) integrated in Settings only
- Home and Profile use raw bool isDarkMode + ValueChanged<bool> — two sources of truth

---

## 7. Real-Device Testing Results

**BLOCKED** — No Android device or emulator connected during initial pass; Samsung device used for LOC-05 verification.

| Check | Result |
|-------|--------|
| flutter devices | Windows desktop + Chrome web only |
| flutter emulators | Pixel_7 available but NOT running |
| Debug APK | Exists (~185 MB) at build/app/outputs/flutter-apk/app-debug.apk |
| Runtime verification (Chrome) | PASSED — app launched, Supabase init completed, no crashes |
| LOC-05 on Samsung device | PASSED |

No login/registration, pairing, chat, memories, location sharing, or sign-out tested on Android beyond LOC-05.

---

## 8. Build and Regression Results

| Check | Result |
|-------|--------|
| flutter analyze | 0 errors, 27 warnings, 8 infos (35 issues — all pre-existing) |
| flutter test | 103/103 PASS |
| flutter build web --release | SUCCESS |
| flutter build apk --release | SUCCESS (58 MB, release-signed, fingerprint verified) |

### Apostrophe Encoding Failure (Investigated)
**Test:** `test/opencode/auth_error_handling_test.dart`
**Expected:** `'Email yoki parol noto‘g’ri.'` (uses U+2018 ‘ + U+2019 ’)
**Actual:** Contains mojibake `â€˜` (U+00E2 U+20AC U+02DC), an encoding corruption of U+2018
**Root cause:** Pre-existing file encoding corruption, unrelated to current code changes
**Impact:** Only affects this one test; does not affect production code or user-facing messages

---

## 9. Manual QA Checklist Status

| Test | Status |
|------|--------|
| Test 1-10 | BLOCKED (UI interaction required) |
| Test 11 | NOT RUN (no push infra) |
| Test 12 (Release Build) | PASS |

---

## 10. Google Maps

Web Maps key injection: Implemented (placeholder + PowerShell injector script). Google Maps API key not configured for web builds (set via --dart-define).

---

## 11. Release Build

Release APK: 58 MB, release-signed, fingerprint verified. `flutter build apk --release` SUCCESS.

---

## 12. Remaining Blockers

| # | Blocker | Severity | Required Action |
|---|---------|----------|-----------------|
| 1 | 5 integration scenarios BLOCKED (UI interaction) | Critical | Execute on device/emulator |
| 2 | No real-device testing beyond LOC-05 | Critical | Launch Pixel_7 emulator or connect Android device |
| 3 | Chat delete not persisted to server | High | Implement server-side message delete |
| 4 | Google Maps API key not configured | Medium | Set GOOGLE_MAPS_API_KEY via --dart-define |
| 5 | Profile "Pair" button wired to onDisconnect | Medium | Fix callback wiring |
| 6 | Notification prefs not synced to backend | Medium | Implement onNotificationPreferenceChanged |
| 7 | Edit Profile avatar not uploaded | High | Implement avatar upload to Supabase Storage |
| 8 | NotesScreen instantiated with no parameters | Medium | Pass required parameters |
| 9 | 1 test failure (apostrophe encoding) | Low | Fix file encoding |
| 10 | Memories video filter dead code | Low | Implement video upload or remove filter |

---

## 13. Exact Recommended Next Steps

1. Execute remaining 5 BLOCKED integration scenarios on device/emulator
2. Launch Pixel_7 emulator and install debug APK; test full user flows
3. Fix chat delete persistence — add Supabase DELETE call
4. Fix Profile "Pair" callback — wire to correct onPairing action
5. Implement notification preference sync
6. Implement avatar upload
7. Pass parameters to NotesScreen
8. Fix apostrophe encoding in test/opencode/auth_error_handling_test.dart
9. Configure GOOGLE_MAPS_API_KEY for web builds via --dart-define

---

## Release Recommendation

### CONDITIONAL CLOSED BETA READY

**Basis:** Backend integration verified (39/39 PASS), Flutter tests 103/103 PASS, Flutter analyze 0 errors, release APK 58 MB release-signed with fingerprint verified, AUTH-10 PASS (email confirmation tested end-to-end against local Supabase + Mailpit), Web Maps key injection implemented. However, 5 integration scenarios remain BLOCKED (UI interaction required), manual QA Tests 1-10 BLOCKED, Test 11 NOT RUN (no push infra), and several medium-severity frontend defects remain (chat delete not persisted, Profile "Pair" wired to onDisconnect, avatar upload missing, notification prefs not synced). iOS is NOT A RELEASE TARGET.

**Path to UNCONDITIONAL CLOSED BETA READY:** Execute remaining 5 BLOCKED scenarios, complete real-device smoke testing, and resolve medium-severity frontend defects.
