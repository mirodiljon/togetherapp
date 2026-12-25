# TOGETHER — Phase 6: Manual QA Preparation & Final Release Audit

**Date:** 2026-11-26  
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

Brief one-line summary of current state and what remains.

---

## 2. Release Integrity — Re-Checked

| Check | Expected | Actual | Status |
|-------|----------|--------|--------|
| APK exists | YES | YES | PASS |
| APK SHA-256 | 941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78 | 941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78 | PASS |
| Package ID | com.example.together | com.example.together | PASS |
| Version name | 1.0.0 | 1.0.0 | PASS |
| Version code | 1 | 1 | PASS |
| Signature scheme | v2 | v2 | PASS |
| Cert SHA-256 | 6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E | 6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e | PASS |
| Not debug-signed | YES | YES | PASS |
| Installed on device | YES | Samsung SM-X205 | PASS |
| Install data preserved | YES | Updated via `adb install -r` | PASS |

No source code changes were made. No rebuild was performed.

---

## 3. Single-Device Manual QA Checklist (Samsung SM-X205)

Instructions: Perform each test on the physical Samsung SM-X205. Record actual result and PASS/FAIL/BLOCKED for each.

### 3.1 Authentication

| Test ID | Test Name | Steps | Expected Result | Actual Result | Status |
|---------|-----------|-------|-----------------|---------------|--------|
| MQA-01 | App launch | Tap Together app icon | App opens, shows either login screen or home screen | | |
| MQA-02 | Login | Enter valid test account credentials on AuthScreen | App navigates to HomeScreen showing partner data | | |
| MQA-03 | Logout | Tap sign-out button on HomeScreen | App returns to WelcomeScreen/AuthScreen | | |
| MQA-04 | AUTH-07 Session Persistence | 1. Log in as test account<br>2. Force-stop app via Settings<br>3. Reopen app | App shows HomeScreen without login prompt (session restored) | | |
| MQA-05 | Invalid credentials | Enter wrong password on AuthScreen | Error message shown, login rejected | | |

### 3.2 Profile

| Test ID | Test Name | Steps | Expected Result | Actual Result | Status |
|---------|-----------|-------|-----------------|---------------|--------|
| MQA-06 | Profile loading | Navigate to Profile tab | Partner name, avatar, couple status visible | | |
| MQA-07 | Profile editing | Tap edit button, change display name, save | Name updated and persisted | | |

### 3.3 Private Notes (MEM-06)

| Test ID | Test Name | Steps | Expected Result | Actual Result | Status |
|---------|-----------|-------|-----------------|---------------|--------|
| MQA-08 | Create note | Navigate to Notes tab, tap +, enter text, save | Note appears in list with timestamp | | |
| MQA-09 | Edit note | Tap existing note, modify text, save | Note text updated | | |
| MQA-10 | Delete note | Swipe/delete note, confirm | Note removed from list | | |
| MQA-11 | Note persistence | Force-stop app, reopen, navigate to Notes | Previously created notes still present | | |

### 3.4 Chat Interface

| Test ID | Test Name | Steps | Expected Result | Actual Result | Status |
|---------|-----------|-------|-----------------|---------------|--------|
| MQA-12 | Chat screen loads | Navigate to Chat tab | Chat interface loads without crash | | |
| MQA-13 | Error states | Observe chat screen for any error dialogs | No crashes or ANRs | | |

### 3.5 Maps (Location)

| Test ID | Test Name | Steps | Expected Result | Actual Result | Status |
|---------|-----------|-------|-----------------|---------------|--------|
| MQA-14 | Map screen loads | Navigate to Location/Map tab | Map screen opens without crash | | |
| MQA-15 | Map tile rendering | Observe map view | Map tiles render (not blank/gray) | | |
| MQA-16 | Location permission grant | Check app settings → Location | "Allow all the time" or "Allow only while using app" | | |
| MQA-17 | Location permission deny/revoke | Revoke location permission in settings | App handles gracefully, no crash | | |
| MQA-18 | Location sharing enable | Tap share location button | Sharing activated, foreground notification shown | | |
| MQA-19 | Location sharing disable | Tap stop sharing button | Sharing stopped, notification removed | | |

### 3.6 App Restart

| Test ID | Test Name | Steps | Expected Result | Actual Result | Status |
|---------|-----------|-------|-----------------|---------------|--------|
| MQA-20 | State persistence | Force-stop app, reopen | App restores to previous screen/state | | |
| MQA-21 | No crash on restart | Force-stop and relaunch multiple times | No crashes or ANRs | | |

---

## 4. Two-Device QA Checklist (CHAT-06, LOC-06, LOC-07)

Instructions: These tests require TWO physical Android devices and TWO separate test accounts. Do not mark any test PASS without evidence from both devices.

Test Accounts:
- Account A: `[test account A]` (already registered, paired)
- Account B: `[test account B]` (already registered, paired)
- Couple ID: `9fd099ef-...` (active pairing)

### 4.1 CHAT-06: Realtime Message Delivery

| Test ID | Test Name | Steps | Expected Result | Device A | Device B | Status |
|---------|-----------|-------|-----------------|----------|----------|--------|
| T2D-01 | Chat screen on both devices | Open chat on Device A (Account A) and Device B (Account B) | Both show chat interface | | | |
| T2D-02 | Message A→B | Type and send message from Device A | Message appears on Device B within 3 seconds | | | |
| T2D-03 | Message B→A | Type and send message from Device B | Message appears on Device A within 3 seconds | | | |
| T2D-04 | No manual refresh | Send messages back and forth | Each message appears automatically without pull-to-refresh | | | |

### 4.2 LOC-06: Location Sharing

| Test ID | Test Name | Steps | Expected Result | Device A | Device B | Status |
|---------|-----------|-------|-----------------|----------|----------|--------|
| T2D-05 | Enable sharing | Enable location sharing on Device A | Foreground notification shown, marker appears on Device B map | | | |
| T2D-06 | Map tile rendering | Observe map on Device B | Map tiles render (not blank/gray) | | | |
| T2D-07 | Location update | Move Device A ~100m, wait 30s | Device A's marker moves on Device B map | | | |
| T2D-08 | Stop sharing | Stop sharing on Device A | Marker stops updating / disappears on Device B | | | |

### 4.3 LOC-07: Location Expiry

| Test ID | Test Name | Steps | Expected Result | Device A | Device B | Status |
|---------|-----------|-------|-----------------|----------|----------|--------|
| T2D-09 | Stop sharing | Stop location sharing on Device A | Sharing stops | | | |
| T2D-10 | Wait for expiry | Wait 5 minutes without re-enabling | Location row expires | | | |
| T2D-11 | Verify expired hidden | Check Device B map after 5+ min | Expired location no longer current (RLS filters `expires_at > now()`) | | | |
| T2D-12 | Re-enable after expiry | Re-enable sharing on Device A | Sharing works again after expiry | | | |

**Status rule:** All two-device tests are BLOCKED until two physical devices are available.

---

## 5. Google Maps Security Audit — Findings

### 5.1 Exposed Key in Git History — CONFIRMED

| Finding | Detail | Status |
|---------|--------|--------|
| Key exposed in git history | 6 commits contain `AIzaSy`: `8374cc3`, `a1be2c2`, `68437e9`, `7d93426`, `0ebf6cc`, `c56cb78` | FAIL — KEY COMPROMISED |
| Key in tracked source files | None found (lib/, android/, web/) | PASS |
| Key in web/index.html | Uses `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` | PASS |
| Key in AndroidManifest.xml | Uses `${GOOGLE_MAPS_API_KEY}` placeholder | PASS |
| local.properties gitignored | YES (`.gitignore` line 23) | PASS |
| local.properties contains real key | YES (configured, not placeholder) — but gitignored | SECURITY RISK if ignore rule removed |

### 5.2 Required Owner Actions

| # | Action | Why | Steps |
|---|--------|-----|-------|
| GMA-01 | Rotate exposed Google Maps API key | Key exists in git history (6 commits) — considered compromised | 1. Go to Google Cloud Console<br>2. Revoke/disable the old key<br>3. Create new Android API key |
| GMA-02 | Restrict new API key | Prevent unauthorized use | 1. Restrict to Android apps<br>2. Restrict to package `com.example.together`<br>3. Restrict to release keystore SHA-1 fingerprint |
| GMA-03 | Configure new key locally | Map tiles need valid key | 1. Add key to `android/local.properties`<br>2. Do NOT commit local.properties |
| GMA-04 | Consider git history cleanup | Remove key from object database | 1. Use `git filter-repo` or BFG Repo-Cleaner<br>2. Requires separate explicit approval<br>3. Do NOT force-push without coordinator approval |

---

## 6. Release Integrity — Final Confirmation

All release integrity checks PASS. No rebuild was performed. The installed APK on Samsung SM-X205 matches the verified build:

| Property | Value |
|----------|-------|
| APK path | `build/app/outputs/flutter-apk/app-release.apk` |
| APK size | 60,836,902 bytes |
| APK SHA-256 | `941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78` |
| Package ID | `com.example.together` |
| Version | 1.0.0 (1) |
| Signing scheme | v2 |
| Cert SHA-256 | `6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e` |
| Keystore alias | `together-upload` |
| Not debug-signed | Confirmed |

---

## 7. Test Status Matrix

### Single-Device Tests (Samsung SM-X205 — Ready to Execute)

| Test ID | Name | Status |
|---------|------|--------|
| MQA-01 | App launch | NOT RUN |
| MQA-02 | Login | NOT RUN |
| MQA-03 | Logout | NOT RUN |
| MQA-04 | AUTH-07 Session Persistence | PARTIAL (previous adb test) |
| MQA-05 | Invalid credentials | NOT RUN |
| MQA-06 | Profile loading | NOT RUN |
| MQA-07 | Profile editing | NOT RUN |
| MQA-08 | Create note | NOT RUN |
| MQA-09 | Edit note | NOT RUN |
| MQA-10 | Delete note | NOT RUN |
| MQA-11 | Note persistence | NOT RUN |
| MQA-12 | Chat screen loads | NOT RUN |
| MQA-13 | Chat error states | NOT RUN |
| MQA-14 | Map screen loads | NOT RUN |
| MQA-15 | Map tile rendering | NOT RUN |
| MQA-16 | Location permission grant | PASS (adb verified) |
| MQA-17 | Location permission deny/revoke | NOT RUN |
| MQA-18 | Location sharing enable | NOT RUN |
| MQA-19 | Location sharing disable | NOT RUN |
| MQA-20 | State persistence | PARTIAL (previous adb test) |
| MQA-21 | No crash on restart | PASS |

### Two-Device Tests (Blocked — Second Device Required)

| Test ID | Name | Status |
|---------|------|--------|
| T2D-01 | Chat screen both devices | BLOCKED |
| T2D-02 | Message A→B | BLOCKED |
| T2D-03 | Message B→A | BLOCKED |
| T2D-04 | No manual refresh | BLOCKED |
| T2D-05 | Enable sharing | BLOCKED |
| T2D-06 | Map tile rendering | BLOCKED |
| T2D-07 | Location update | BLOCKED |
| T2D-08 | Stop sharing | BLOCKED |
| T2D-09 | Stop sharing (expiry) | BLOCKED |
| T2D-10 | Wait for expiry | BLOCKED |
| T2D-11 | Verify expired hidden | BLOCKED |
| T2D-12 | Re-enable after expiry | BLOCKED |

---

## 8. Remaining Blockers

| # | Blocker | Severity | Status | Required Action |
|---|---------|----------|--------|-----------------|
| 1 | Single-device visual QA not completed | High | NOT RUN | Owner must manually test MQA-01 through MQA-21 on Samsung SM-X205 |
| 2 | Map tile rendering not verified | Medium | NOT RUN | Owner must observe map tiles on device (requires Maps API key configured) |
| 3 | Two-device QA not performed | High | BLOCKED | Obtain second Android device; execute T2D-01 through T2D-12 |
| 4 | Google Maps API key exposed in Git history | High | NEEDS OWNER ACTION | Rotate key in Google Cloud Console; consider history cleanup |

---

## 9. Exact Owner Actions (Execution Order)

1. **Manual single-device QA** — Execute MQA-01 through MQA-21 on Samsung SM-X205 using the checklists in Section 3. Record actual results.
2. **Rotate exposed Maps API key** — Go to Google Cloud Console, revoke the old key (found in 6 git commits), create a new one.
3. **Configure new Maps key** — Add to `android/local.properties` (do not commit).
4. **Obtain second device** — For two-device QA (T2D-01 through T2D-12).
5. **Execute two-device QA** — Run CHAT-06, LOC-06, LOC-07 tests.
6. **Verify map tiles** — Confirm map tiles render on device with valid API key.
7. **Consider git history cleanup** — `git filter-repo` or BFG Repo-Cleaner (separate approval required).
8. **Distribute APK privately** — Only after all QA tests pass.

---

## 10. Final Verdict

**PARTIALLY VERIFIED**

The Release APK is built, signed, and installed on Samsung SM-X205. Automated checks pass (103/103 tests, 0 analyze errors). Single-device QA is ready to execute but not yet visually confirmed. Two-device QA is blocked. Google Maps API key is exposed in git history and requires rotation.

**Do not claim production readiness until:**
- All single-device MQA tests are PASS
- All two-device T2D tests are PASS
- Map tile rendering is confirmed on device
- Exposed API key is rotated