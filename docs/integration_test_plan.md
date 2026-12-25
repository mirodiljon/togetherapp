# Together — Supabase Staging Integration Test Plan

**Environment:** Staging Supabase (`txwkalakavvfaxmndfwe.supabase.co`)
**Config source:** `lib/core/supabase_config.dart:1-11`, `config/staging.json`
**Flutter version:** 3.47.9
**Supabase client:** `supabase_flutter: ^2.18.3` (`pubspec.yaml:39`)

## 1. Staging Configuration Verification

### `lib/core/supabase_config.dart`

| Line | Constant | Staging value source | Production value source |
|------|----------|----------------------|-------------------------|
| 1 | `isStaging` | `bool.fromEnvironment('STAGING', defaultValue: false)` | — |
| 3-5 | `supabaseUrl` | `'https://txwkalakavvfaxmndfwe.supabase.co'` | `'https://nthwhpkeoexepzcvvlki.supabase.co'` |
| 7-9 | `supabaseKey` | `String.fromEnvironment('STAGING_SUPABASE_KEY')` | `String.fromEnvironment('PRODUCTION_SUPABASE_KEY')` |
| 11 | `googleMapsApiKey` | `String.fromEnvironment('GOOGLE_MAPS_API_KEY')` (same both) | same |

All three environment variables are resolved at **Dart compile time** via `String.fromEnvironment` / `bool.fromEnvironment`. They are **not** read from `config/staging.json` at runtime. To run Flutter with staging config, pass them as dart-defines:

```
flutter test --dart-define=STAGING=true \
  --dart-define=STAGING_SUPABASE_KEY=[REDACTED] \
  --dart-define=GOOGLE_MAPS_API_KEY=[REDACTED]
```

### `config/staging.json`

Reference values only (not consumed by code):

```json
{
  "STAGING": "true",
  "STAGING_SUPABASE_KEY": "[REDACTED]",
  "GOOGLE_MAPS_API_KEY": "[REDACTED]"
}
```

**Security note:** `STAGING_SUPABASE_KEY` is a **publishable (anon) key**, safe to embed in the client. The service_role key must never be exposed in Flutter (`AGENTS.md` Critical Security Rules).

## 2. Existing Test Setup

**File:** `test/widget_test.dart` (6 tests, 0 Supabase connection tests)

| Line(s) | Test | Kind | Connects to Supabase? |
|---------|------|------|----------------------|
| 10-29 | welcome screen presents the sign-in and registration actions | widget | No |
| 31-53 | welcome screen presents English actions when selected | widget | No |
| 55-72 | auth errors explain common sign-up and sign-in failures | unit | No |
| 74-85 | notes retain their text, id, and creation time | unit | No |
| 87-101 | shared location freshness never labels old data as live | unit | No |
| 103-119 | shared location rows without coordinates are not mapped | unit | No |

**`flutter test` with `STAGING=true`** — ran successfully, all 6 tests passed:

```
00:00 +0: loading %USERPROFILE%/Documents/togetherapp/test/widget_test.dart
00:00 +0: welcome screen presents the sign-in and registration actions
00:00 +1: welcome screen presents English actions when selected
00:00 +2: auth errors explain common sign-up and sign-in failures
00:00 +3: notes retain their text, id, and creation time
00:01 +4: shared location freshness never labels old data as live
00:01 +5: shared location rows without coordinates are not mapped
00:01 +6: All tests passed!
```

No `integration_test/` directory exists; there are no device-dependent integration tests yet.

## 3. Supabase Methods / RPCs Under Test

Key client entry points used by the app (`lib/main.dart:22`, `supabase = Supabase.instance.client`):

- `supabase.auth.signUp(email, password, emailRedirectTo, data)` — `lib/main.dart:316`
- `supabase.auth.signInWithPassword(email, password)` — `lib/main.dart:333`
- `supabase.auth.signOut()` — `lib/main.dart:1727`
- `supabase.auth.resetPasswordForEmail(email, redirectTo)` — `lib/main.dart:241`
- `supabase.auth.currentUser`, `supabase.auth.currentSession`, `supabase.auth.onAuthStateChange`
- `supabase.from('profiles')`, `.from('couple_members')`, `.from('messages')`, `.from('memories')`, `.from('shared_diary_entries')`, `.from('shared_locations')`, `.from('app_notifications')` — select/insert/update/delete
- `supabase.rpc('get_my_pairing_info')` — returns `{is_paired, couple_id, partner_id, partner_profile}` — `lib/main.dart:680`
- `supabase.rpc('create_pair_invite')` — returns `{code, expires_at}` — supabase migrations `20261106040000_idempotent_backend_schema.sql:627`
- `supabase.rpc('request_pairing', params: {'p_code': code})` — returns UUID — `...:690`
- `supabase.rpc('approve_pair_request', params: {'p_request_id': id})` — returns UUID — `...:793`
- `supabase.rpc('reject_pair_request', params: {'p_request_id': id})` — returns bool — `...:877`
- `supabase.rpc('mark_messages_as_read', params: {'p_couple_id': id})` — returns void — `...:902`
- `supabase.rpc('set_message_important', params: {'p_message_id', 'p_is_important'})` — returns bool — `...:1351`
- `supabase.rpc('start_my_location_sharing')` — returns void — `...:932`
- `supabase.rpc('update_my_location', params: {'p_latitude', 'p_longitude'})` — returns void — `...:964`
- `supabase.rpc('stop_my_location_sharing')` — returns void — `...:1007`
- `supabase.rpc('get_pair_disconnect_status')` — returns `{requested_by_me, requested_by_partner}` — `...:1024`
- `supabase.rpc('request_pair_disconnect')` — returns bool — `...:1069`
- `supabase.rpc('decline_pair_disconnect_request')`, `supabase.rpc('cancel_pair_disconnect_request')` — returns void — `...:1033, 1053`
- `supabase.storage.from('avatars'|'memories'|'chat-attachments').upload/createSignedUrl`
- `supabase.channel(...)`, `.onPostgresChanges(...)`, `.subscribe(...)` — realtime

Database schema: `supabase/migrations/20261106040000_idempotent_backend_schema.sql`
RLS security test (psql, disposable DB): `supabase/tests/test_rls_security.sql`

## 4. Integration Test Script (46 Tests)

Each test below assumes two test users (User A / User B) already registered on staging, or registered within the Auth tests. Tests run against the **staging** Supabase instance with `STAGING=true`.

### 4.1 Auth (8 tests)

| # | Test name | Flutter method / RPC | Expected Supabase response | Pass / fail criteria |
|---|-----------|----------------------|---------------------------|----------------------|
| A1 | User A can sign up with new email | `supabase.auth.signUp(email, password, data: {'display_name': 'A'})` | `AuthResponse` with `user` non-null; `session` may be null if email confirmation required | PASS: user created, profile row inserted via `handle_new_user` trigger. FAIL: `AuthException` or no user. |
| A2 | User B can sign up with new email | `supabase.auth.signUp(email, password, data: {'display_name': 'B'})` | `AuthResponse` with `user` non-null | PASS: user B created. FAIL: error or duplicate email. |
| A3 | User A signs in with password | `supabase.auth.signInWithPassword(email, password)` | `AuthResponse` with non-null `session` and `user` | PASS: session active, `currentUser` == User A. FAIL: invalid credentials error. |
| A4 | Wrong password is rejected | `supabase.auth.signInWithPassword(email, 'wrong')` | `AuthException` with 'Invalid login credentials' | PASS: exception thrown, mapped to 'Email yoki parol noto‘g‘ri.'. FAIL: no error or wrong message. |
| A5 | Unconfirmed email is rejected | `supabase.auth.signInWithPassword(email, password)` (unconfirmed) | `AuthException` with 'Email not confirmed' | PASS: exception thrown. FAIL: sign-in succeeds without confirmation. |
| A6 | Password reset email sent | `supabase.auth.resetPasswordForEmail(email, redirectTo: 'together://login-callback')` | No exception; reset email dispatched | PASS: no error thrown. FAIL: `AuthException`. |
| A7 | Signed-in user profile is readable | `supabase.from('profiles').select().eq('id', user.id).maybeSingle()` | Profile row with `display_name` from sign-up metadata | PASS: profile returned. FAIL: null or wrong fields. |
| A8 | User can sign out | `supabase.auth.signOut()` | `currentSession == null`, `onAuthStateChange` emits signed-out | PASS: session cleared. FAIL: session still present. |

### 4.2 Pairing (8 tests)

| # | Test name | Flutter method / RPC | Expected Supabase response | Pass / fail criteria |
|---|-----------|----------------------|---------------------------|----------------------|
| P1 | User A creates pairing invite | `supabase.rpc('create_pair_invite')` | Table `{code: 6-char [A-HJ-NP-Z2-9], expires_at}` | PASS: valid 6-char code, expiry ~10 min. FAIL: exception or bad format. |
| P2 | Invite code format validated | `supabase.rpc('create_pair_invite')` ? check `code` | `code !~ '^[A-HJ-NP-Z2-9]{6}$'` is false | PASS: code matches regex. FAIL: invalid chars/length. |
| P3 | User B requests pairing with A's code | `supabase.rpc('request_pairing', params: {'p_code': code})` | Returns `UUID` request id | PASS: request created, status pending. FAIL: 'invalid or expired' error. |
| P4 | User B lists incoming pair requests | `supabase.rpc('list_pair_requests')` | Table rows where `receiver_id == B`, status pending | PASS: request from A visible. FAIL: empty or wrong sender. |
| P5 | User A approves B's request | `supabase.rpc('approve_pair_request', params: {'p_request_id': id})` | Returns `UUID` couple_id | PASS: couple created, both members in `couple_members`. FAIL: 'already paired' or 'unavailable'. |
| P6 | Pairing info reflects active couple | `supabase.rpc('get_my_pairing_info')` (User A) | `{is_paired: true, couple_id, partner_id: B, partner_profile}` | PASS: paired=true, partner profile present (no phone_number). FAIL: not paired or missing partner. |
| P7 | User B cannot approve A's request (non-owner) | `supabase.rpc('approve_pair_request', params: {'p_request_id': id})` as B | `AuthException` / insufficient_privilege | PASS: denied. FAIL: approval succeeds. |
| P8 | Rejected request cannot be reused | `supabase.rpc('reject_pair_request', params: {'p_request_id': id})` then re-approve | Returns false on re-approve / request unavailable | PASS: second attempt fails. FAIL: rejected request still approvable. |

### 4.3 Chat (7 tests)

| # | Test name | Flutter method / RPC | Expected Supabase response | Pass / fail criteria |
|---|-----------|----------------------|---------------------------|----------------------|
| C1 | User A sends text message | `supabase.from('messages').insert({couple_id, sender_id: A, content, media_type: 'text'})` | Inserted row with `is_read=false`, `read_at=null` | PASS: message stored, partner notification created via trigger. FAIL: RLS denial or constraint violation. |
| C2 | User B sees messages for the couple | `supabase.from('messages').select().eq('couple_id', coupleId).order('created_at')` | Includes A's message | PASS: B reads A's message. FAIL: empty or missing. |
| C3 | Cross-couple messages are hidden | `supabase.from('messages').select().eq('couple_id', otherCoupleId)` | Empty result | PASS: zero rows. FAIL: any row returned. |
| C4 | User B marks messages as read | `supabase.rpc('mark_messages_as_read', params: {'p_couple_id': coupleId})` | Void; partner messages `is_read=true`, `read_at` set | PASS: unread count drops to 0. FAIL: messages still unread. |
| C5 | Direct read-receipt update denied | `supabase.from('messages').update({is_read: true, read_at: now()})` (no RPC) | `insufficient_privilege` | PASS: denied. FAIL: update succeeds. |
| C6 | User A toggles message important | `supabase.rpc('set_message_important', params: {'p_message_id': msgId, 'p_is_important': true})` | Returns `true` | PASS: `is_important=true` on the row. FAIL: false or cross-couple message. |
| C7 | User A deletes own message | `supabase.from('messages').delete().eq('id', msgId)` | Deleted row | PASS: message gone. FAIL: still present or deletion of partner's message allowed. |

### 4.4 Memories (7 tests)

| # | Test name | Flutter method / RPC | Expected Supabase response | Pass / fail criteria |
|---|-----------|----------------------|---------------------------|----------------------|
| M1 | User A uploads memory image to Storage | `supabase.storage.from('memories').upload(filePath, file)` | Uploaded object at `{coupleId}/{userA}_N.ext` | PASS: object exists. FAIL: RLS denial or wrong path format. |
| M2 | User A inserts memory row | `supabase.from('memories').insert({couple_id, user_id: A, image_url, caption})` | Inserted row matching storage path constraint | PASS: memory retrievable. FAIL: path format mismatch rejected. |
| M3 | User B lists couple memories | `supabase.from('memories').select().eq('couple_id', coupleId).order('memory_date', ascending: false)` | Includes A's memory | PASS: B sees memory. FAIL: empty. |
| M4 | Cross-couple memories hidden | `supabase.from('memories').select().eq('couple_id', otherCoupleId)` | Empty | PASS: zero rows. FAIL: any row returned. |
| M5 | User A toggles favorite | `supabase.from('memories').update({is_favorite: true}).eq('id', memId)` | Updated row `is_favorite=true` | PASS: favorite flipped. FAIL: no change or cross-couple. |
| M6 | User A deletes own memory | `supabase.from('memories').delete().eq('id', memId)` + Storage delete | Row and object removed | PASS: both gone. FAIL: remnants remain. |
| M7 | Realtime channel receives memory insert | `supabase.channel('memories_room_$coupleId').onPostgresChanges(insert, 'memories')` | Payload with new record | PASS: insert event received by subscribed client. FAIL: no event. |

### 4.5 Diary (6 tests)

| # | Test name | Flutter method / RPC | Expected Supabase response | Pass / fail criteria |
|---|-----------|----------------------|---------------------------|----------------------|
| D1 | User A creates diary entry | `supabase.from('shared_diary_entries').insert({couple_id, author_id: A, title, body})` | Inserted row; partner notification (kind='diary') via trigger | PASS: entry stored + notification created. FAIL: missing notification. |
| D2 | User B lists couple diary entries | `supabase.from('shared_diary_entries').select().eq('couple_id', coupleId).order('entry_date', ascending: false)` | Includes A's entry | PASS: B sees entry. FAIL: empty. |
| D3 | Cross-couple diary hidden | `supabase.from('shared_diary_entries').select().eq('couple_id', otherCoupleId)` | Empty | PASS: zero rows. FAIL: any row returned. |
| D4 | Cross-couple insert denied | `supabase.from('shared_diary_entries').insert({couple_id: otherCoupleId, ...})` | `insufficient_privilege` | PASS: denied. FAIL: insert succeeds. |
| D5 | User A updates own entry | `supabase.from('shared_diary_entries').update({title, body}).eq('id', entryId)` | Updated row; `updated_at` via trigger | PASS: title/body changed. FAIL: no change. |
| D6 | User A deletes own entry | `supabase.from('shared_diary_entries').delete().eq('id', entryId)` | Deleted row | PASS: entry gone. FAIL: still present. |

### 4.6 Location (6 tests)

| # | Test name | Flutter method / RPC | Expected Supabase response | Pass / fail criteria |
|---|-----------|----------------------|---------------------------|----------------------|
| L1 | User A starts location sharing | `LocationSharingService.start(client)` / `supabase.rpc('start_my_location_sharing')` | `shared_locations` row created for A with null coords | PASS: row exists for A. FAIL: exception or no row. |
| L2 | User A updates location | `supabase.rpc('update_my_location', params: {'p_latitude': 41.3111, 'p_longitude': 69.2797})` | Void; row updated with coords in range | PASS: latitude/longitude stored. FAIL: 'not enabled' or out-of-range error. |
| L3 | User B sees A's location | `supabase.from('shared_locations').select().eq('couple_id', coupleId)` | Row for A with valid coords | PASS: B reads A's coordinates. FAIL: null/missing coords. |
| L4 | Invalid coordinates rejected | `supabase.rpc('update_my_location', params: {'p_latitude': 91, 'p_longitude': 69})` | `AuthException` 'Coordinates are outside the valid range.' | PASS: error thrown. FAIL: invalid coords accepted. |
| L5 | Direct location update denied | `supabase.from('shared_locations').update({latitude: 0, longitude: 0}).eq('user_id', partnerId)` | `insufficient_privilege` | PASS: denied. FAIL: partner's location overwritten. |
| L6 | User A stops location sharing | `supabase.rpc('stop_my_location_sharing')` / `LocationSharingService.stop(client)` | `shared_locations` row for A deleted | PASS: no row for A. FAIL: row persists. |

### 4.7 Notifications (4 tests)

| # | Test name | Flutter method / RPC | Expected Supabase response | Pass / fail criteria |
|---|-----------|----------------------|---------------------------|----------------------|
| N1 | Message insert creates notification | Insert message as A; query `app_notifications` | Row `{kind: 'message', recipient_id: B, reference_id: msgId}` | PASS: notification exists for B. FAIL: none. |
| N2 | Diary insert creates notification | Insert diary as A; query `app_notifications` | Row `{kind: 'diary', recipient_id: B, reference_id: entryId}` | PASS: notification exists for B. FAIL: none. |
| N3 | User B lists own notifications | `supabase.from('app_notifications').select().eq('recipient_id', B).order('created_at', ascending: false)` | B's unread notifications | PASS: B sees notifications. FAIL: empty or includes other couple. |
| N4 | User B marks notification read | `supabase.from('app_notifications').update({'read_at': now()}).eq('id', notifId).eq('recipient_id', B)` | Updated row `read_at` set | PASS: read_at not null. FAIL: still null or cross-couple read denied. |

## 5. Executability in This Environment

### What CAN be run (`flutter test`, headless on host, no device needed)

- The existing 6 unit/widget tests in `test/widget_test.dart` — **PASS** (verified with `STAGING=true`).
- Pure-Dart unit tests for `authErrorMessage`, `NoteItem`, `isSharedLocationStale`, `SharedLocation.tryParse` — runnable headless.
- Any future test that only exercises Dart logic without Supabase network, device sensors, camera, or maps — runnable headless.

### What CANNOT be run here (no physical device / emulator)

| Category | Reason |
|----------|--------|
| `integration_test` package tests | Flutter integration tests require a running Android emulator, iOS simulator, or physical device; none available in this environment. `flutter test` runs unit/widget tests only. |
| `geolocator` GPS position (`LocationSharingService.start`, `update_my_location` with real position) | Requires device location services / GPS; headless host has no location provider. |
| `image_picker` (camera / photo library) | Requires device media storage; unavailable headless. |
| `google_maps_flutter` map rendering | Requires emulator/device with Google Play Services; unavailable headless. |
| `flutter_foreground_task` background location service | Android/iOS-only; cannot run on headless host. |
| Supabase Auth email confirmation flow | `signUp` may leave `session == null` pending email verification; requires a real, accessible inbox and network access to staging Supabase. Cannot confirm without a deliverable email address. |
| Storage upload/download tests | Requires actual binary files and network access to staging Supabase Storage; network to staging not verified in this environment. |
| Realtime channel tests over WebSocket | Requires sustained network connection to staging Supabase; not verified here. |

### Recommended path to execute the 46 integration tests

1. Provision an Android emulator or physical device.
2. Configure Supabase Auth redirect allow-list to include `together://login-callback` (see `lib/main.dart:32-35`).
3. Use two real email addresses accessible for confirmation, or disable email confirmations on the staging Auth provider for the test window.
4. Pass dart-defines for `STAGING`, `STAGING_SUPABASE_KEY`, `GOOGLE_MAPS_API_KEY` (values in `config/staging.json`).
5. Add `integration_test` to `dev_dependencies` and place tests under `test/integration/`, then run `flutter test --dart-define=STAGING=true test/integration/`.
6. Pair tests that mutate shared data (pairing, disconnect) so User A and User B tests run against the same couple; clean up couples/invites between runs.
