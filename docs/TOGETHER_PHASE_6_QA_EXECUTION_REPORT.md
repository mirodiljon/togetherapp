# TOGETHER — Phase 6 QA Execution Report

**Date:** 2026-11-27  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Device:** Samsung SM-X205 (serial [device serial]), Android 14  
**APK:** `build/app/outputs/flutter-apk/app-release.apk`  
**APK SHA-256:** `941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78`  
**Package ID:** `com.example.together`  
**Version:** 1.0.0 (1)  
**Current Verdict:** PARTIALLY VERIFIED  

---

## 1. Executive Summary

Brief one-line summary: APK is verified, signed, and previously installed on Samsung SM-X205. Device is currently not connected via ADB. Single-device manual QA (MQA-01 to MQA-21) is ready for owner execution but not yet performed. Two-device QA is blocked. Google Maps API key is exposed in git history and requires rotation.

---

## 2. Device Connectivity Status

| Check | Result |
|-------|--------|
| ADB command | `%USERPROFILE%\AppData\Local\Android\Sdk\platform-tools\adb.exe devices -l` |
| Output | `List of devices attached` (empty — no devices) |
| Device connected | NO |
| Device serial | None |
| Device authorized | N/A |
| Exit code | 0 |

**Next step:** Owner must connect Samsung SM-X205 via USB, enable USB debugging in Developer Options, and authorize the computer on the device screen.

---

## 3. Release Integrity — Verified

| Check | Expected | Actual | Status |
|-------|----------|--------|--------|
| APK exists | YES | YES | PASS |
| APK size | 60,836,902 bytes | 60,836,902 bytes | PASS |
| APK SHA-256 | 941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78 | 941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78 | PASS |
| Package ID | com.example.together | com.example.together | PASS |
| Version name | 1.0.0 | 1.0.0 | PASS |
| Version code | 1 | 1 | PASS |
| Signature scheme | v2 | v2 | PASS |
| Cert SHA-256 | 6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E | 6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e | PASS |
| Not debug-signed | YES | YES | PASS |
| Keystore alias | together-upload | together-upload | PASS |
| Gradle hard failure on missing config | YES | YES | PASS |

No source code changes were made. No rebuild was performed. The existing verified APK is preserved.

---

## 4. Previously Verified Automated Checks

| Check | Result | Evidence |
|-------|--------|----------|
| Flutter analyze | PASS | 0 errors, 25 warnings, 7 infos |
| Flutter test | PASS | 103/103 passed |
| Release build | SUCCEEDED | Exit code 0 |
| APK signature verification | PASS | v2 scheme, signer verified |
| Cert fingerprint match | PASS | Matches keystore |
| Not debug-signed | PASS | CN=mimi (not Android Debug) |
| App launch on device | PASS | MainActivity visible=true (previous session) |
| App restart without crash | PASS | Force-stop + relaunch succeeded |
| Location permissions granted | PASS | ACCESS_FINE_LOCATION + ACCESS_BACKGROUND_LOCATION both granted=true |
| Maps logcat check | PASS | No Maps authorization errors |
| No crashes/ANRs | PASS | logcat + dropbox: zero crash records |

---

## 5. Manual QA Execution Report (Samsung SM-X205)

Instructions: Owner must perform each test on the physical device. Record actual result and PASS/FAIL/BLOCKED. Do not mark any test as PASS without actual visual evidence.

### 5.1 Test Classification

| Category | Tests | Can Be Automated? | Reason |
|----------|-------|-------------------|--------|
| App launch/foreground | MQA-01 | PARTIAL | adb can launch but cannot verify screen state visually |
| Login/logout | MQA-02, MQA-03 | NO | Requires credential entry and visual screen confirmation |
| Session persistence | MQA-04 | PARTIAL | adb can force-stop/relaunch but cannot verify HomeScreen vs WelcomeScreen |
| Invalid credentials | MQA-05 | NO | Requires credential entry |
| Profile | MQA-06, MQA-07 | NO | Requires visual navigation and editing |
| Private Notes | MQA-08 to MQA-11 | NO | Requires visual tab navigation, note creation/editing |
| Chat interface | MQA-12, MQA-13 | NO | Requires visual navigation |
| Maps | MQA-14 to MQA-19 | NO | Requires visual tile inspection, location permission UI |
| App restart | MQA-20, MQA-21 | PARTIAL | adb can force-stop/relaunch but cannot verify state restoration visually |

### 5.2 Single-Device Manual QA Execution Table (MQA-01 to MQA-21)

| Test ID | Test Name | Preconditions | Exact Manual Steps | Expected Result | Actual Result | Status |
|---------|-----------|---------------|-------------------|-----------------|---------------|--------|
| MQA-01 | App launch | Device connected, app installed | Tap Together app icon on home screen | App opens, shows either login screen or home screen | | NOT RUN |
| MQA-02 | Login | App shows AuthScreen | Enter valid test account credentials, tap sign-in | App navigates to HomeScreen showing partner data | | NOT RUN |
| MQA-03 | Logout | App shows HomeScreen | Tap sign-out button | App returns to WelcomeScreen/AuthScreen | | NOT RUN |
| MQA-04 | AUTH-07 Session Persistence | Test account logged in | 1. Log in<br>2. Force-stop app via Settings<br>3. Reopen app | App shows HomeScreen without login prompt | | NOT RUN |
| MQA-05 | Invalid credentials | App shows AuthScreen | Enter wrong password, tap sign-in | Error message shown, login rejected | | NOT RUN |
| MQA-06 | Profile loading | App shows HomeScreen | Navigate to Profile tab | Partner name, avatar, couple status visible | | NOT RUN |
| MQA-07 | Profile editing | Profile screen visible | Tap edit, change display name, save | Name updated and persisted | | NOT RUN |
| MQA-08 | Create note | App shows Notes tab | Tap +, enter text, save | Note appears in list with timestamp | | NOT RUN |
| MQA-09 | Edit note | Note exists in list | Tap note, modify text, save | Note text updated | | NOT RUN |
| MQA-10 | Delete note | Note exists in list | Swipe/delete note, confirm | Note removed from list | | NOT RUN |
| MQA-11 | Note persistence | Notes created | Force-stop app, reopen, navigate to Notes | Previously created notes still present | | NOT RUN |
| MQA-12 | Chat screen loads | App shows Chat tab | Navigate to Chat tab | Chat interface loads without crash | | NOT RUN |
| MQA-13 | Chat error states | Chat screen visible | Observe screen | No crashes or ANRs | | NOT RUN |
| MQA-14 | Map screen loads | App shows Location/Map tab | Navigate to Location/Map tab | Map screen opens without crash | | NOT RUN |
| MQA-15 | Map tile rendering | Map screen visible | Observe map view | Map tiles render (not blank/gray) | | NOT RUN |
| MQA-16 | Location permission grant | App installed | Check app settings → Location | "Allow all the time" or "Allow only while using app" | PASS (adb verified) | PASS |
| MQA-17 | Location permission deny/revoke | Location permission granted | Revoke location permission in settings | App handles gracefully, no crash | | NOT RUN |
| MQA-18 | Location sharing enable | Location screen visible | Tap share location button | Sharing activated, foreground notification shown | | NOT RUN |
| MQA-19 | Location sharing disable | Sharing enabled | Tap stop sharing button | Sharing stopped, notification removed | | NOT RUN |
| MQA-20 | State persistence | App in any state | Force-stop app, reopen | App restores to previous screen/state | | NOT RUN |
| MQA-21 | No crash on restart | App installed | Force-stop and relaunch multiple times | No crashes or ANRs | PASS (previous session) | PASS |

**Status key:** NOT RUN = test not yet performed by owner; PASS = verified; FAIL = test performed and failed; BLOCKED = cannot perform due to missing prerequisite.

### 5.3 Safe Installation Procedure (Preserving App Data)

If the app needs to be reinstalled or updated:

1. **Verify certificate match first:**
   - Run `adb shell pm path com.example.together` to get installed APK path
   - Pull installed APK: `adb pull <path> /tmp/installed.apk`
   - Verify with `apksigner print-certs --verbose /tmp/installed.apk`
   - Compare SHA-256 fingerprint with `6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e`
   - If mismatch: STOP — do not install

2. **Install using update mode (preserves data):**
   - `adb install -r build/app/outputs/flutter-apk/app-release.apk`
   - The `-r` flag allows reinstallation while preserving existing app data and cache
   - Do NOT use `adb uninstall` before installing
   - Do NOT clear app data or cache

3. **If Android rejects update:**
   - STOP immediately — signature or package mismatch
   - Do not force installation
   - Report the error

---

## 6. Two-Device QA Execution Report (CHAT-06, LOC-06, LOC-07)

All two-device tests are BLOCKED until a second physical Android device is available.

### 6.1 Test Accounts

| Account | Email | Status |
|---------|-------|--------|
| Account A | `[test account A]` | Already registered, paired |
| Account B | `[test account B]` | Already registered, paired |
| Couple ID | `9fd099ef-...` | Active pairing |

### 6.2 Two-Device Test Matrix

| Test ID | Test Name | Steps | Expected Result | Device A | Device B | Status |
|---------|-----------|-------|-----------------|----------|----------|--------|
| T2D-01 | Chat screen both devices | Open chat on Device A (Account A) and Device B (Account B) | Both show chat interface | | | BLOCKED |
| T2D-02 | Message A→B | Type and send message from Device A | Message appears on Device B within 3 seconds | | | BLOCKED |
| T2D-03 | Message B→A | Type and send message from Device B | Message appears on Device A within 3 seconds | | | BLOCKED |
| T2D-04 | No manual refresh | Send messages back and forth | Each message appears automatically without pull-to-refresh | | | BLOCKED |
| T2D-05 | Enable sharing | Enable location sharing on Device A | Foreground notification shown, marker appears on Device B map | | | BLOCKED |
| T2D-06 | Map tile rendering | Observe map on Device B | Map tiles render (not blank/gray) | | | BLOCKED |
| T2D-07 | Location update | Move Device A ~100m, wait 30s | Device A's marker moves on Device B map | | | BLOCKED |
| T2D-08 | Stop sharing | Stop sharing on Device A | Marker stops updating / disappears on Device B | | | BLOCKED |
| T2D-09 | Stop sharing (expiry) | Stop location sharing on Device A | Sharing stops | | | BLOCKED |
| T2D-10 | Wait for expiry | Wait 5 minutes without re-enabling | Location row expires | | | BLOCKED |
| T2D-11 | Verify expired hidden | Check Device B map after 5+ min | Expired location no longer current (RLS filters `expires_at > now()`) | | | BLOCKED |
| T2D-12 | Re-enable after expiry | Re-enable sharing on Device A | Sharing works again after expiry | | | BLOCKED |

**Status rule:** All two-device tests remain BLOCKED until two physical devices with separate accounts are available.

---

## 7. Google Maps API Key Exposure — Security Review

### 7.1 Findings

| Check | Finding | Status |
|-------|---------|--------|
| Key in tracked source files (lib/, android/, web/) | None found | PASS |
| Key in web/index.html | Uses `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` | PASS |
| Key in AndroidManifest.xml | Uses `${GOOGLE_MAPS_API_KEY}` placeholder | PASS |
| local.properties gitignored | YES (`.gitignore` line 23) | PASS |
| local.properties contains real key | YES (configured) | SECURITY RISK if ignore rule removed |
| Key in git history | 6 commits contain `AIzaSy`: `8374cc3`, `a1be2c2`, `68437e9`, `7d93426`, `0ebf6cc`, `c56cb78` | FAIL — KEY COMPROMISED |

### 7.2 Secure Rotation Steps (Owner Action Required)

**Never print or expose the API key value.**

| Step | Action | Reason |
|------|--------|--------|
| GMA-01 | Revoke old key in Google Cloud Console | Key exists in git history — considered compromised |
| GMA-02 | Create new Android API key | Replace compromised key |
| GMA-03 | Restrict new key | Restrict to Android apps, package `com.example.together`, release keystore SHA-1 fingerprint |
| GMA-04 | Configure locally | Add new key to `android/local.properties` (do NOT commit) |
| GMA-05 | Consider git history cleanup | Use `git filter-repo` or BFG Repo-Cleaner (separate approval required, do NOT force-push) |

### 7.3 SHA-1 Fingerprint for Key Restriction

| Property | Value |
|----------|-------|
| Release keystore SHA-256 fingerprint | `6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e` |
| Keystore alias | `together-upload` |

Use the SHA-256 fingerprint above when restricting the new API key in Google Cloud Console.

---

## 8. Tests Requiring a Second Android Device

| Test ID | Test Name | Why Two Devices |
|---------|-----------|-----------------|
| T2D-01 | Chat screen both devices | Both accounts must be online simultaneously |
| T2D-02 | Message A→B | Real-time delivery between two users |
| T2D-03 | Message B→A | Real-time delivery in reverse direction |
| T2D-04 | No manual refresh | Both devices must show live updates |
| T2D-05 | Enable sharing | Device A shares, Device B observes |
| T2D-06 | Map tile rendering | Device B observes Device A's marker |
| T2D-07 | Location update | Device A moves, Device B observes |
| T2D-08 | Stop sharing | Device A stops, Device B observes change |
| T2D-09 | Stop sharing (expiry) | Device A stops sharing |
| T2D-10 | Wait for expiry | Time-based expiry observed on Device B |
| T2D-11 | Verify expired hidden | Device B confirms expired location hidden |
| T2D-12 | Re-enable after expiry | Device A re-enables, Device B observes |

**All T2D tests are BLOCKED until a second device is available.**

---

## 9. Preserved Evidence

| Evidence | Value | Location |
|----------|-------|----------|
| APK path | `build/app/outputs/flutter-apk/app-release.apk` | Project root |
| APK size | 60,836,902 bytes | Verified 2026-11-26 |
| APK SHA-256 | `941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78` | Verified 2026-11-26 |
| Cert SHA-256 | `6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e` | Matches keystore |
| Package ID | `com.example.together` | Verified |
| Version | 1.0.0 (1) | Verified |
| Signing scheme | v2 | Verified |
| Not debug-signed | Confirmed | Verified |

**No rebuild was performed. No source code changes were made.**

---

## 10. Remaining Blockers

| # | Blocker | Severity | Status | Required Action |
|---|---------|----------|--------|-----------------|
| 1 | Device not connected via ADB | High | NOT RUN | Connect Samsung SM-X205, enable USB debugging, authorize computer |
| 2 | Single-device manual QA not completed | High | NOT RUN | Owner must execute MQA-01 through MQA-21 |
| 3 | Map tile rendering not verified | Medium | NOT RUN | Owner must observe map tiles on device (requires Maps API key configured) |
| 4 | Two-device QA not performed | High | BLOCKED | Obtain second Android device; execute T2D-01 through T2D-12 |
| 5 | Google Maps API key exposed in Git history | High | NEEDS OWNER ACTION | Rotate key in Google Cloud Console (found in 6 commits) |

---

## 11. Exact Next Action Required from Owner

1. **Connect Samsung SM-X205** via USB, enable USB debugging in Developer Options, authorize computer on device screen
2. **Verify ADB connectivity:** `adb devices -l` should show `[device serial] device`
3. **Execute single-device QA:** Perform MQA-01 through MQA-21 manually on the device, recording actual results
4. **Rotate exposed Maps API key:** In Google Cloud Console, revoke the old key and create a new one
5. **Configure new Maps key:** Add to `android/local.properties` (do not commit)
6. **Obtain second device:** For two-device QA (T2D-01 through T2D-12)
7. **Execute two-device QA:** Run CHAT-06, LOC-06, LOC-07 tests
8. **Consider git history cleanup:** `git filter-repo` or BFG Repo-Cleaner (separate approval required, do NOT force-push)

---

## 12. Final Verdict

**PARTIALLY VERIFIED**

The Release APK is built, signed, and verified. Automated checks pass (103/103 tests, 0 analyze errors). The app was previously installed and launched on Samsung SM-X205. However, single-device manual QA has not been visually confirmed, two-device QA is blocked, and the Google Maps API key exposed in git history requires rotation.

**Do not claim production readiness until:**
- All single-device MQA tests are PASS
- All two-device T2D tests are PASS
- Map tile rendering is confirmed on device
- Exposed API key is rotated
