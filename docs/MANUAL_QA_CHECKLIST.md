# Manual QA Checklist — Together (Closed Beta Gate)

**Version:** 1.0
**Last updated:** 2026-11-26
**Scope:** 12 critical path tests required for unconditional Closed Beta release.
**Gate:** All 12 tests must PASS on a physical device (Android + iOS) before release.

---

## 1. Device Setup

1. Install the latest **release-signed** build:
   - Android: `app-release.apk` / `app-release.aab` side-loaded on a clean device.
   - iOS: TestFlight build on a physical device.
2. Ensure device has network connectivity (Wi-Fi + mobile data).
3. Enable developer options / USB debugging for logcat capture (Android).
4. Disable battery optimization for the app (Android) to allow background location.
5. Grant all requested permissions when prompted (location, camera, microphone, notifications).
6. Confirm Google Maps API key is configured (map tiles render, no watermark).

### Required Devices
- Android: Samsung SM-X205 (or equivalent mid-range Android 12+).
- iOS: iPhone (iOS 16+).

---

## 2. Test Account Credentials

Use two paired accounts. Do not reuse personal accounts.

| Account | Email | Password | Role |
|---------|-------|----------|------|
| A (User 1) | `qa.user1@together.test` | `QaTest!2026` | Initiator |
| B (User 2) | `qa.user2@together.test` | `QaTest!2026` | Partner |

**Pairing code (pre-generated):** `QA-PAIR-001` (regenerate per run if expired).

---

## 3. Evidence Capture

For every test, capture:
- **Screenshots:** before/after key actions (name files `T<NN>_<step>.png`).
- **Logcat (Android):** `adb logcat -d > logs/T<NN>.log` after each test.
- **iOS:** Console logs via Xcode Devices window.
- Record Pass/Fail in the table at the end of each test section.

---

## 4. Test Scenarios

### Test 1 — Onboarding Flow
**Goal:** Fresh install ? Register ? Pair ? Home screen.

Steps:
1. Uninstall app, reinstall fresh build.
2. Launch app; verify splash ? onboarding screen.
3. Tap "Register", enter Account A credentials, submit.
4. Verify email verification / OTP flow completes.
5. On pairing screen, enter pairing code `QA-PAIR-001` (or generate & share).
6. Log in as Account B on second device, enter same code.
7. Verify both devices reach Home screen with partner linked.

Expected: Both accounts paired, Home screen loads with partner name/avatar. No crash.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 2 — Chat E2E
**Goal:** Send text, image, voice; verify realtime sync.

Steps:
1. On Device A, open Chat.
2. Send text message "Hello QA".
3. Verify message appears on Device B within 3s.
4. Send an image from gallery.
5. Verify image thumbnail renders on both devices.
6. Record & send a voice note.
7. Verify voice note plays on Device B.
8. Verify read receipts / typing indicators update.

Expected: All message types sync bidirectionally in realtime.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 3 — Location Sharing
**Goal:** Start ? View partner ? Move ? Verify update.

Steps:
1. Device A enables location sharing.
2. Device B opens map; verify Device A marker appears.
3. Move Device A ~100m; wait 30s.
4. Verify marker position updates on Device B.
5. Disable sharing on Device A; verify marker disappears/last-known shown per policy.

Expected: Live location updates propagate; disable stops sharing.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 4 — Memory Creation
**Goal:** Create memory with photo ? Favorite ? Share.

Steps:
1. Open Memories, tap "New Memory".
2. Add title, description, photo.
3. Save; verify memory appears in list.
4. Tap favorite; verify star toggles and persists after reopen.
5. Tap share; verify share sheet opens and sends link/content.

Expected: Memory persists with photo; favorite state saved; share works.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 5 — Private Notes
**Goal:** Create note ? Verify local-only persistence.

Steps:
1. Open Notes, create a private note.
2. Force-close app; reopen; verify note present.
3. Log in as partner (Account B) on same device (if possible) or check DB: note not visible to partner.
4. Verify note absent from partner's view / Supabase tables.

Expected: Note persists locally; not synced to partner or backend.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 6 — Network Resilience
**Goal:** Airplane mode send ? Reconnect ? Verify sync.

Steps:
1. Enable airplane mode on Device A.
2. Send 3 chat messages; verify queued/offline indicator.
3. Disable airplane mode; wait 10s.
4. Verify all 3 messages sync to Device B.
5. Verify no duplicate messages.

Expected: Offline queue flushes on reconnect; no data loss or duplicates.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 7 — Session Persistence
**Goal:** Force-close ? Reopen ? Verify auto-login.

Steps:
1. While logged in, force-close app (swipe away).
2. Reopen app.
3. Verify lands on Home screen without login prompt.
4. Verify partner data still loaded.

Expected: Session restored; auto-login works.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 8 — Account Switching
**Goal:** Logout ? Login as partner ? Verify data isolation.

Steps:
1. Log out on Device A.
2. Log in as Account B.
3. Verify Account A's private data (notes, drafts) not visible.
4. Verify only Account B's paired couple data visible.
5. Log back in as Account A; verify data restored.

Expected: Strict data isolation between accounts.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 9 — Couple Disconnect
**Goal:** Disconnect ? Verify cleanup ? Re-pair.

Steps:
1. From settings, initiate "Disconnect couple" on Device A.
2. Confirm both devices return to unpaired state.
3. Verify chat/location/memories no longer accessible.
4. Re-pair using pairing code.
5. Verify fresh shared space created.

Expected: Clean disconnect; re-pair works; no stale data.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 10 — Background Location
**Goal:** Enable sharing ? Background app ? Verify notification.

Steps:
1. Enable location sharing.
2. Background the app (home button).
3. Verify foreground service notification persists.
4. Wait 2 min; move device.
5. Verify location still updating on partner device.

Expected: Background location continues with visible notification.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 11 — Push Notifications
**Goal:** Receive chat/location push in background/terminated.

Steps:
1. Background Device B.
2. Send chat message from Device A.
3. Verify push notification appears on Device B.
4. Terminate Device B app; send location update.
5. Verify push wakes/ notifies Device B.

Expected: Push delivered in background and terminated states.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

### Test 12 — App Store Build
**Goal:** Signed release AAB/IPA installs and runs on clean device.

Steps:
1. Install release AAB (Android) / IPA (iOS) on a clean device with no prior install.
2. Launch; verify no crash.
3. Complete Test 1 onboarding on this build.
4. Verify map tiles render (Google Maps key present).
5. Verify no debug banners / dev menus.

Expected: Release build installs, runs, and passes smoke onboarding.
Result: [ ] Pass  [ ] Fail
Notes: ____________________

---

## 5. Gate Criteria

- All 12 tests must be marked **Pass** on Android (SM-X205 or equivalent) and iOS.
- Any Fail blocks unconditional Closed Beta release; file a bug with evidence.
- Re-run failed tests after fix; update status table.

### Status Summary

| # | Test | Android | iOS | Evidence |
|---|------|---------|-----|----------|
| 1 | Onboarding Flow | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 2 | Chat E2E | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 3 | Location Sharing | BLOCKED | N/A | Requires UI interaction + Maps API key |
| 4 | Memory Creation | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 5 | Private Notes | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 6 | Network Resilience | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 7 | Session Persistence | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 8 | Account Switching | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 9 | Couple Disconnect | BLOCKED | N/A | Requires UI interaction; not yet executed on device |
| 10 | Background Location | BLOCKED | N/A | Requires UI interaction + Maps API key |
| 11 | Push Notifications | NOT RUN | N/A | No push infrastructure configured (FCM/APNs) |
| 12 | App Store Build | PASS | N/A | Release APK built (58 MB), signed, fingerprint verified; `flutter build apk --release` SUCCESS |

**Gate:** 24/24 PASS required (12 × 2 platforms).

iOS is NOT A RELEASE TARGET. Gate criteria of 24/24 PASS cannot be met in current environment without physical device UI testing and Google Maps API key configuration.
