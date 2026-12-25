# TOGETHER V1 — Final Manual Device QA Runbook

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Flutter SDK:** 3.47.9 | **Dart SDK:** 3.13.7  
**Status:** REALTIME VERIFIED — DEVICE QA PENDING  

**WARNING:** Do not claim any test has passed. All tests below are PENDING until executed on physical devices.

---

## 0. Required Test Accounts and Devices

| Item | Value |
|------|-------|
| Device 1 (Account A) | Samsung SM-X205, serial [device serial], ADB-authorized |
| Device 2 (Account B) | Second Android device OR Pixel_7 emulator (emulator-5554) |
| Account A email | `[test account A]` (already created, paired) |
| Account B email | `[test account B]` (already created, paired) |
| Couple ID | `9fd099ef-...` (active pairing) |
| Local Supabase | Docker running, `supabase start` on API port 54321, DB port 54322 |
| ADB reverse | `adb -s [device serial] reverse tcp:54321 tcp:54321` (Device 1 only) |

**Single-device limitation:** Tests 3, 4, and 5 require two devices. Test 1 can run on Device 1 only. Test 2 can run on Device 1 only (partner isolation check requires Supabase query or second device).

---

## 1. Test 1 — AUTH-07: Session Restart

### Screen and Implementation Facts
- **Screen:** `WelcomeScreen` (unauthenticated) → `HomeScreen` (authenticated)
- **Implementation:** `AuthGate` in `lib/main.dart` line 124 uses `StreamBuilder<AuthState>` on `supabase.auth.onAuthStateChange`. If `supabase.auth.currentSession != null`, shows `HomeScreen`; otherwise shows `WelcomeScreen`.
- **No explicit token storage:** Relies on Supabase client's built-in session persistence.

### Preconditions
1. Account A (`[test account A]`) is registered and verified.
2. Device 1 has the app installed (debug APK or release APK).
3. Device 1 is connected to local Supabase (API port 54321 via ADB reverse).
4. Account A is signed in and on the Home screen.

### Step-by-Step Instructions

**Step 1 — Sign in as Account A:**
1. Launch the app on Device 1.
2. If on `WelcomeScreen`, tap "Kirish" (Log In) or "Ro'yxatdan o'tish" (Register).
3. On `AuthScreen`, enter email `[test account A]` and the account password.
4. Tap "Kirish" (Log In).
5. Verify the app navigates to `HomeScreen` showing "Salom, [name]" and partner data.

**Step 2 — Close the app:**
1. From `HomeScreen`, swipe the app away from the recents screen (Android task switcher).
2. Alternatively, go to Android Settings → Apps → Together → Force Stop.

**Step 3 — Restart the app:**
1. Reopen the Together app from the launcher.
2. Observe the initial screen.

### Expected Result
- App lands on `HomeScreen` without showing a login prompt.
- Partner data (name, avatar, couple status) is restored.
- No crash or freeze on startup.

### Failure Indicators
- App shows `WelcomeScreen` or `AuthScreen` instead of `HomeScreen` (session not restored).
- Crash or freeze on startup.
- Empty profile or missing partner data.
- Error dialog shown.

### Evidence to Record
- Screenshot of `HomeScreen` after restart.
- Logcat: `adb -s [device serial] logcat -d > logs/AUTH-07.log`
- Time of restart and time of reopen.

---

## 2. Test 2 — MEM-06: Private Notes

### Screen and Implementation Facts
- **Screen:** `NotesScreen` (`lib/notes_screen.dart`), tab index 4 in bottom navigation, label "Eslatmalar" (Notes).
- **Storage mechanism:** Private notes stored locally in `SharedPreferences` with key `together_notes_v1_${userId}` (line 66-67 of notes_screen.dart).
- **NOT synced to Supabase:** Notes are device-local only. The `_storageKey` includes the authenticated user's ID, so different accounts get different storage keys.
- **Auth state listener:** `initState` subscribes to `onAuthStateChange` and reloads notes on auth change (lines 76-78).
- **UI toggle:** Segmented button between "Umumiy kundalik" (Shared diary) and "Shaxsiy" (Private). Private notes view shows "Shaxsiy eslatmalar" header.

### Preconditions
1. Account A signed in on Device 1.
2. Account B signed in on Device 2 (or Supabase access for partner isolation check).
3. Both accounts paired.

### Step-by-Step Instructions

**Step 1 — Create a private note:**
1. On Device 1, navigate to the Notes tab (tab 4, "Eslatmalar" icon).
2. Ensure the "Shaxsiy" (Private) segment is selected (not "Umumiy kundalik").
3. Tap the + (add) button — labeled "Yangi eslatma qo'shish" (Add a note).
4. In the dialog titled "Yangi eslatma" (New note), enter unique text content.
5. Tap "Saqlash" (Save).
6. Verify the note appears in the private notes list with timestamp.

**Step 2 — Close and reopen the app:**
1. Force-close the app (swipe away from recents or Force Stop).
2. Reopen the app.
3. Navigate back to Notes tab, ensure "Shaxsiy" segment is selected.
4. Verify the note is still present with the same text.

**Step 3 — Verify notes are not exposed to paired account:**
1. On Device 2, sign in as Account B.
2. Navigate to Notes tab on Device 2.
3. Verify Account A's note does NOT appear in Account B's private notes list.

**Alternative for partner isolation (if only one device):** Query Supabase directly or verify that Account B's SharedPreferences key (`together_notes_v1_${accountB_userId}`) is different from Account A's key.

### Expected Result
- Note persists after app restart with identical text.
- Note is not visible to Account B on Device 2.
- Notes are stored locally, not in Supabase tables.

### Failure Indicators
- Note missing after app restart.
- Note text changed or corrupted.
- Account A's note visible to Account B.
- Crash when creating or viewing notes.

### Evidence to Record
- Screenshot of private note before restart.
- Screenshot of private note after restart.
- Screenshot of Account B's notes tab showing no Account A note.
- Logcat: `adb -s [device serial] logcat -d > logs/MEM-06.log`

---

## 3. Test 3 — CHAT-06: Realtime Message Delivery

### Screen and Implementation Facts
- **Screen:** `TogetherV3Chat` (`lib/features/chat/together_v3_chat.dart`), tab index 1, label "Suhbat" (Chat).
- **Realtime channel:** `chat_room_${coupleId}` (line 92).
- **Event handlers:**
  - INSERT on `messages` table: adds new message to local list (lines 94-112).
  - DELETE on `messages` table: removes deleted message from local list (lines 114-132).
- **Typing broadcast:** Separate channel `typing_${coupleId}` for typing indicators.
- **Initial load:** Fetches messages from Supabase if `_messages` is empty (lines 149-172).

### Preconditions
1. Account A signed in on Device 1, Chat screen open.
2. Account B signed in on Device 2, Chat screen open.
3. Both accounts paired to the same couple (`9fd099ef-...`).
4. Local Supabase running with realtime enabled.
5. ADB reverse configured on Device 1: `adb -s [device serial] reverse tcp:54321 tcp:54321`.

### Step-by-Step Instructions

**Step 1 — Verify message delivery:**
1. On Device 1, type "CHAT-06 test" in the message input field.
2. Tap send.
3. Observe Device 2: message should appear within 3 seconds without manual refresh.
4. On Device 2, type "CHAT-06 reply" and send.
5. Observe Device 1: reply should appear within 3 seconds.

**Step 2 — Verify realtime update without manual refresh:**
1. Ensure both devices remain on the Chat screen.
2. Send messages back and forth.
3. Verify each message appears on the receiving device automatically (no pull-to-refresh or screen reload needed).

**Step 3 — Verify reconnection after temporary network interruption:**
1. On Device 1, enable airplane mode briefly (5-10 seconds).
2. Send a message while offline — verify it either queues or shows an error.
3. Disable airplane mode.
4. Verify the message sends and appears on Device 2 after reconnection.

**Step 4 — Verify message deletion synchronization:**
1. On Device 1, long-press a message you sent (within 5 minutes).
2. Tap "Delete" in the actions sheet.
3. Confirm deletion.
4. Observe Device 2: the deleted message should disappear from the chat list (via realtime DELETE event handler).

### Expected Result
- Messages sync bidirectionally in realtime (< 3 seconds).
- No manual refresh required.
- Messages survive brief network interruption and sync on reconnection.
- Deleted messages removed from both devices via realtime DELETE.

### Failure Indicators
- Message not received on partner device within 10 seconds.
- Duplicate messages appear.
- Message fails to send after network reconnection.
- Deleted message remains visible on partner device.
- Error SnackBar shown on send or delete.

### Evidence to Record
- Screenshots of chat on both devices after each message exchange.
- Logcat from both devices.
- Time stamps of sent and received messages.

---

## 4. Test 4 — LOC-06: Location Sharing

### Screen and Implementation Facts
- **Screen:** `LocationScreen` (`lib/location_screen.dart`), tab index 2, label "Xarita" (Map).
- **Permissions:** `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION` (AndroidManifest.xml).
- **Enable flow:** `_enableSharing()` checks GPS enabled, location permission granted, then calls `LocationSharingService.start()` which:
  1. Requests notification permission.
  2. Gets current position via `Geolocator`.
  3. Calls RPC `start_my_location_sharing()` (creates shared_locations row with 5-minute expiry).
  4. Calls `_saveLocation()` → RPC `update_my_location()`.
  5. Starts FlutterForegroundTask for background updates every 20 seconds.
- **Stop flow:** `_stopSharing()` calls `LocationSharingService.stop()` which calls RPC `stop_my_location_sharing()` and stops the foreground service.
- **Map:** Uses `google_maps_flutter` package. Requires Google Maps API key.
- **Status UI:** Button toggles between "Joylashuvimni ulashish" (Share my location) and "Ulashishni to'xtatish" (Stop sharing).
- **Foreground service notification:** Shown while sharing, with "Stop" button.

### Required Android Permissions
| Permission | Purpose |
|------------|---------|
| ACCESS_COARSE_LOCATION | Approximate location |
| ACCESS_FINE_LOCATION | Precise location |
| ACCESS_BACKGROUND_LOCATION | Background location updates |
| FOREGROUND_SERVICE | Run foreground service |
| FOREGROUND_SERVICE_LOCATION | Location foreground service type |
| POST_NOTIFICATIONS | Show sharing notification |

### Preconditions
1. **Google Maps API key MUST be configured** in `android/local.properties` (see Section 6).
2. Account A signed in on Device 1, Location screen open.
3. Account B signed in on Device 2, Location screen open.
4. Both accounts paired.
5. Location permissions granted on both devices when prompted.
6. "Har doim ruxsat berish" (Allow all the time) selected for background location.

### Step-by-Step Instructions

**Step 1 — Enable sharing on Device A:**
1. On Device 1, navigate to Location tab (tab 2, map icon).
2. Tap "Joylashuvimni ulashish" (Share my location).
3. Grant location permission if prompted.
4. Select "Har doim ruxsat berish" (Allow all the time) in Android settings if prompted.
5. Verify foreground service notification appears: "Joylashuvingiz ulashilmoqda" (Your location is being shared).
6. Verify button changes to "Ulashishni to'xtatish" (Stop sharing).

**Step 2 — View shared location on Device B:**
1. On Device 2, navigate to Location tab.
2. Wait for Device A's marker to appear on the map.
3. Verify Device A's avatar/marker shows at a location.

**Step 3 — Verify location updates:**
1. Move Device 1 approximately 100 meters.
2. Wait 30 seconds (foreground task updates every 20 seconds).
3. Verify Device A's marker moves on Device 2's map.

**Step 4 — Stop sharing:**
1. On Device 1, tap "Ulashishni to'xtatish" (Stop sharing) OR tap the "Stop" button in the foreground service notification.
2. Verify the foreground service notification disappears.
3. Verify button changes back to "Joylashuvimni ulashish" (Share my location).

**Step 5 — Verify sharing has stopped:**
1. On Device 2, verify Device A's marker disappears or shows as stale/last-known.
2. Move Device 1 again; verify Device A's position does NOT update on Device 2.

### Expected Result
- Device A's marker appears on Device B's map after enabling sharing.
- Marker moves as Device A moves.
- Foreground service notification visible while sharing.
- Marker stops updating after sharing is stopped.
- No crash when enabling/disabling sharing.

### Failure Indicators
- Map tiles don't render (missing or invalid Google Maps API key).
- Marker doesn't appear on partner device.
- Position doesn't update after moving device.
- No foreground service notification while sharing.
- Crash when enabling location sharing.
- Location permission denied and not recoverable.

### Evidence to Record
- Screenshot of Device 1 location screen with sharing enabled (showing notification).
- Screenshot of Device 2 map showing Device A's marker.
- Screenshot after Device A moves (marker updated).
- Screenshot after stopping sharing.
- Logcat from both devices.

---

## 5. Test 5 — LOC-07: Location Expiry

### Screen and Implementation Facts
- **Migration:** `20261110201624_location_expiry_enforcement.sql` adds `expires_at` column to `shared_locations`.
- **Expiry duration:** 5 minutes from last update (`expires_at = now() + INTERVAL '5 minutes'`).
- **RLS policy:** `shared_locations_select_active_couple` filters `expires_at > now()` — expired rows hidden from couple members even before database cleanup runs.
- **Cleanup function:** `cleanup_expired_shared_locations()` (service_role only) deletes rows where `expires_at <= now()`.
- **start_my_location_sharing():** Inserts row with `expires_at = now() + INTERVAL '5 minutes'` and NULL coordinates (session enabled, no position yet).
- **update_my_location():** Sets `expires_at = now() + INTERVAL '5 minutes'` on each update. Deletes expired row first, then updates. Raises exception if sharing not enabled or expired.
- **Client-side staleness:** `lib/location_screen.dart` line 17: `_staleAfter = Duration(minutes: 2)` — UI marks location as stale after 2 minutes without update (`isSharedLocationStale` function).

### Preconditions
1. Same as Test 4 (Google Maps API key configured, both accounts paired, location permissions granted).
2. Location sharing enabled on Device 1.
3. Device A's location visible on Device 2's map.

### Step-by-Step Instructions

**Step 1 — Create location record:**
1. On Device 1, enable location sharing (as in Test 4, Step 1).
2. Verify Device A's location appears on Device 2's map.

**Step 2 — Stop location updates:**
1. On Device 1, stop location sharing (tap "Ulashishni to'xtatish" or notification Stop button).
2. Verify foreground service notification disappears.

**Step 3 — Wait for expiry:**
1. Wait 5 minutes (location rows expire 5 minutes after last `update_my_location` call).
2. During this time, do NOT re-enable sharing or move Device 1.

**Step 4 — Verify expired data is no longer current:**
1. On Device 2, check the map after 5 minutes.
2. Device A's location should no longer be treated as current (RLS filters `expires_at > now()`).
3. The marker should be gone or marked as stale.

**Step 5 — Verify after app restart:**
1. On Device 1, force-close and reopen the app.
2. Navigate to Location tab.
3. Verify Device A's location is not shown as active (no current marker).
4. Re-enable sharing to confirm it works again.

### Expected Result
- Location row expires 5 minutes after last update.
- Expired rows hidden from partner view via RLS (`expires_at > now()`).
- After app restart, expired location is not restored as active.
- Re-enabling sharing after expiry works correctly.

### Failure Indicators
- Location remains visible on partner device after 5+ minutes without updates.
- Expired location shows as active after app restart.
- Cannot re-enable sharing after expiry.
- Crash related to location queries.

### Evidence to Record
- Screenshot of Device 2 map before expiry (marker visible).
- Screenshot of Device 2 map after 5 minutes (marker gone or stale).
- Screenshot after Device 1 restart.
- Logcat from both devices.
- Time stamps of when sharing was stopped and when expiry was checked.

---

## 6. Google Maps Prerequisites

### Configuration Status (Inspected)

| Item | File | Line | Status |
|------|------|------|--------|
| Application ID | `android/app/build.gradle.kts` | 27 | `applicationId = "com.example.together"` |
| API key placeholder in Manifest | `android/app/src/main/AndroidManifest.xml` | 15-17 | `com.google.android.geo.API_KEY` = `${GOOGLE_MAPS_API_KEY}` |
| API key loading from local.properties | `android/app/build.gradle.kts` | 32-33 | Reads `GOOGLE_MAPS_API_KEY`, default `""` |
| Google Maps API key in local.properties | `android/local.properties` | — | **MISSING** — no entry present |
| Web Maps script placeholder | `web/index.html` | 22 | `key=__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` |
| Web key injector script | `tools/inject_web_maps_key.ps1` | — | Created; reads `$env:GOOGLE_MAPS_API_KEY` |
| Flutter env var | `lib/core/supabase_config.dart` | — | `googleMapsApiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY')` |

### Missing Key Behavior
- **Android:** Empty API key → Google Maps tiles will not load. Map view shows gray/blank area. No crash, but location sharing map feature is non-functional.
- **Web:** Placeholder key → Maps JavaScript API fails to load. No crash, but feature non-functional.

### Owner Setup Instructions (Do Not Share Real Key)

1. **Google Cloud Console:**
   - Create or select a project.
   - Enable these APIs:
     - Maps SDK for Android
     - Maps JavaScript API
     - Maps Static API

2. **Create API credentials:**
   - **Android API key:** Restrict to package `com.example.together` with the release keystore SHA-1 fingerprint:
     - Keystore: `android/together-upload-key.jks`
     - Alias: `together-upload`
     - Fingerprint: `6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e`
   - **Web API key:** Restrict as needed for your web domain.

3. **Add to local.properties** (append to `android/local.properties`):
   ```
   GOOGLE_MAPS_API_KEY=<your_android_api_key>
   ```
   **Never share this key. Never commit it to git.**

4. **Set for web builds** (PowerShell, before `flutter build web`):
   ```powershell
   $env:GOOGLE_MAPS_API_KEY="<your_web_api_key>"
   ```
   Then run `tools/inject_web_maps_key.ps1` after build.

5. **Rebuild:** `flutter build apk --release` after adding the key.

---

## 7. Tests That Cannot Be Performed With One Device

| Test | Can run on 1 device? | Reason |
|------|---------------------|--------|
| AUTH-07 | YES | Session restart on single device |
| MEM-06 | PARTIAL | Create note + restart = YES; partner isolation check requires Supabase query or Device 2 |
| CHAT-06 | NO | Requires two devices for bidirectional realtime delivery |
| LOC-06 | NO | Requires two devices + Google Maps API key |
| LOC-07 | NO | Requires two devices + Google Maps API key |

---

## 8. Remaining Owner Actions

| # | Action | Priority | Details |
|---|--------|----------|---------|
| 1 | Configure Google Maps API key | Critical | Add `GOOGLE_MAPS_API_KEY` to `android/local.properties`; enable Maps APIs in GCP |
| 2 | Execute AUTH-07 on Device 1 | Critical | Session restart test |
| 3 | Execute MEM-06 on Device 1 | Critical | Private notes persistence + partner isolation |
| 4 | Execute CHAT-06 (Devices 1+2) | Critical | Requires second device for realtime chat |
| 5 | Execute LOC-06 (Devices 1+2) | Critical | Requires Maps API key + second device |
| 6 | Execute LOC-07 (Devices 1+2) | Critical | Requires Maps API key + second device |
| 7 | Re-run regression after changes | High | `flutter analyze`, `flutter test`, `flutter build apk --release` |

---

## 9. Test Status Summary

| # | Test | Status | Device(s) Required | Blocked By |
|---|------|--------|-------------------|------------|
| 1 | AUTH-07 — Session Restart | PENDING | Device 1 | None |
| 2 | MEM-06 — Private Notes | PENDING | Device 1 (+ Device 2 for partner isolation) | None |
| 3 | CHAT-06 — Realtime Delivery | PENDING | Devices 1 + 2 | Second device |
| 4 | LOC-06 — Location Sharing | PENDING | Devices 1 + 2 | Google Maps API key + second device |
| 5 | LOC-07 — Location Expiry | PENDING | Devices 1 + 2 | Google Maps API key + second device |

**All five tests are PENDING. None have been executed.**

**Final verdict: NOT READY for Android Closed Beta.** Device QA has not been performed. Google Maps API key is not configured. Do not claim release readiness without physical-device evidence.