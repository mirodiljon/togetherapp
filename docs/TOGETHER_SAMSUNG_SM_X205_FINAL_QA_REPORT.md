# TOGETHER — Samsung SM-X205 Final Device QA Report

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Device:** Samsung SM-X205 (serial [device serial]), Android 14  
**APK:** `build/app/outputs/flutter-apk/app-release.apk`  
**APK SHA-256:** `941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78`  
**Package ID:** `com.example.together`  
**Version:** 1.0.0 (1)  
**Final Verdict:** PARTIALLY VERIFIED  

---

## 1. Executive Summary

One-line summary: APK installed and verified on Samsung SM-X205. App launches, restarts without crash, permissions granted, no crashes/ANRs. Screen-level QA (login, notes, chat, maps) partially blocked due to Flutter widget inspection limitations. Map tile rendering not verified.

---

## 2. Device Information

| Property | Value |
|----------|-------|
| Model | Samsung SM-X205 |
| Serial | [device serial] |
| Android version | 14 |
| Authorized | YES (state: device) |
| Transport ID | 3 |

---

## 3. APK Verification Results

| Check | Expected | Actual | Status |
|-------|----------|--------|--------|
| File exists | YES | YES | PASS |
| SHA-256 | 941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78 | 941100E9339CC30A2DD9E29733065409E0080DD24503D67FDA1A8BC38B95DC78 | PASS |
| Package ID | com.example.together | com.example.together | PASS |
| Version name | 1.0.0 | 1.0.0 | PASS |
| Version code | 1 | 1 | PASS |
| Signature scheme | v2 | v2 | PASS |
| Cert SHA-256 | 6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E | 6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e | PASS |
| Not debug-signed | YES | YES | PASS |
| Installed via update (-r) | YES | YES | PASS |

---

## 4. Device QA Test Results

| Test ID | Test Name | Status | Evidence | Notes |
|---------|-----------|--------|----------|-------|
| DQA-01 | App launch and foreground | PASS | `dumpsys activity` shows MainActivity visible=true, topResumedActivity | App running on device |
| DQA-02 | Login / Logout screen | NOT RUN | Screenshot captured but not readable (Flutter widgets no uiautomator text) | Visual inspection blocked |
| DQA-03 | AUTH-07 Session Restart | PARTIAL | App force-stopped and relaunched successfully into MainActivity, task #1742 | Screen state (HomeScreen vs WelcomeScreen) not determinable |
| DQA-04 | MEM-06 Private Notes | NOT RUN | Cannot navigate to tabs without screen coordinates | Visual inspection blocked |
| DQA-05 | Chat Interface | NOT RUN | Cannot navigate to Chat tab | Visual inspection blocked |
| DQA-06 | Maps Screen Loading | NOT RUN | Cannot navigate to Map tab | Visual inspection blocked |
| DQA-06b | Maps Logcat Check | PASS | No Maps authorization errors in logcat for com.example.together | No "API key" errors |
| DQA-07 | Location Permission | PASS | ACCESS_FINE_LOCATION: granted=true; ACCESS_BACKGROUND_LOCATION: granted=true | Both location permissions granted |
| DQA-08 | App Restart State Persistence | PARTIAL | Force stop + relaunch succeeded, no crash | Previous state restoration not visually verifiable |
| DQA-09 | Error States / Crashes | PASS | logcat filtered for FATAL/Exception/AndroidRuntime/ANR: no crash records; dropbox: 0 entries | No crashes or ANRs |

---

## 5. Maps Verification

| Check | Result |
|-------|--------|
| Map screen loads without crash | NOT RUN — cannot navigate to Map tab |
| Map tiles render | NOT RUN — cannot visually inspect |
| Maps API key authorization errors | PASS — none in logcat |
| Location permissions granted | PASS — both ACCESS_FINE_LOCATION and ACCESS_BACKGROUND_LOCATION |

**Maps QA Status: NOT RUN** — Actual map tile rendering requires physical-device visual inspection that could not be performed via adb alone.

---

## 6. Installation Details

| Property | Value |
|----------|-------|
| Previous version | 1.0.0 (already installed) |
| Install method | `adb install -r` (update, data preserved) |
| Install result | Success |
| Certificate match | YES — same keystore, alias `together-upload` |
| Data cleared | NO |
| App uninstalled | NO |

---

## 7. Files Created During QA

| File | Description | Readable |
|------|-------------|----------|
| `screen1.png` | Pre-restart screenshot (187 KB) | NO (image) |
| `screen_restart.png` | Post-restart screenshot (179 KB) | NO (image) |
| `window1.xml` | UI hierarchy dump (7.8 KB) | YES — no Flutter widget text |

---

## 8. Remaining Blockers

| # | Blocker | Severity | Required Action |
|---|---------|----------|-----------------|
| 1 | Visual QA blocked | High | Owner must manually test on device: login, notes, chat, maps screens |
| 2 | Two-device QA not performed | High | Obtain second device for CHAT-06, LOC-06, LOC-07 |
| 3 | Map tile rendering not verified | Medium | Physical device test needed to confirm Maps API key works |
| 4 | Git history key exposure | High | Rotate exposed Google Maps API key in GCP (found in 6 commits) |

---

## 9. Final Verdict

**PARTIALLY VERIFIED**

The APK is correctly built, signed, and installed on Samsung SM-X205. Core stability checks pass (launch, restart, permissions, no crashes). However, screen-level functional QA (login, notes, chat, maps) and map tile rendering could not be completed due to visual inspection limitations. Two-device QA remains blocked.

Do not claim production readiness until all device QA tests are completed manually on physical devices.
