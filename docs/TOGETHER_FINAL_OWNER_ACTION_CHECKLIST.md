# TOGETHER — Final Owner Action Checklist

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**APK:** `build/app/outputs/flutter-apk/app-release.apk` (signed, verified)  
**APK SHA-256:** `9D5E8C235EA4C3BF0F4FF8DFF457C3606090CCF706332A7CB1597D16D82228AD`  

---

## Part A — Confirmed Completed Work

List everything already verified/complete (8 reports worth):

| # | Item | Evidence/Source | Status |
|---|------|-----------------|--------|
| A1 | Flutter analyze: 0 errors | docs/TOGETHER_FINAL_PRIVATE_RELEASE_READINESS_REPORT.md | PASS |
| A2 | Flutter tests: 103/103 passed | docs/TOGETHER_FINAL_PRIVATE_RELEASE_READINESS_REPORT.md | PASS |
| A3 | Release APK built and signed | docs/TOGETHER_PRIVATE_APK_NO_MAPS_KEY_REPORT.md | PASS |
| A4 | APK signature verified (v2, cert SHA-256 matches keystore) | docs/TOGETHER_KEYSTORE_SIGNING_VERIFICATION.md | PASS |
| A5 | APK SHA-256 checksum recorded | docs/TOGETHER_FINAL_PRIVATE_RELEASE_READINESS_REPORT.md | PASS |
| A6 | Release signing config verified (no debug fallback) | docs/TOGETHER_KEYSTORE_SIGNING_VERIFICATION.md | PASS |
| A7 | Keystore recovered: android/together-upload-key.jks, alias together-upload | docs/TOGETHER_KEYSTORE_SIGNING_VERIFICATION.md | PASS |
| A8 | Git exclusions confirmed (key.properties, *.jks, local.properties) | docs/TOGETHER_GOOGLE_MAPS_VERIFICATION.md | PASS |
| A9 | RLS, storage, RPC auth, secrets, location consent all verified | docs/TOGETHER_FINAL_PRIVATE_RELEASE_READINESS_REPORT.md | PASS |
| A10 | Exposed API key redacted from tracked docs (8 occurrences, 3 files) | docs/TOGETHER_SECURITY_REMEDIATION_REPORT.md | PASS |

---

## Part B — Outstanding Owner Actions

### B1 — One Android Device Required

| # | Action | Why Needed | Steps | Evidence Required | PASS Criteria |
|---|--------|------------|-------|-------------------|---------------|
| B1.1 | Connect Samsung SM-X205 (serial [device serial]) | Device already ADB-authorized per `adb devices -l` | 1. Connect device via USB<br>2. Run `adb devices -l` to confirm<br>3. Install APK: `adb install -r build/app/outputs/flutter-apk/app-release.apk`<br>4. Launch app | `adb devices -l` shows device | Device listed, app installed |
| B1.2 | AUTH-07: Session Restart | Verify session persists after app restart | 1. Sign in as Account A (`[test account A]`)<br>2. Force-close app<br>3. Reopen app<br>4. Verify HomeScreen without login prompt | Screenshot of HomeScreen after restart, logcat | App lands on HomeScreen, no login prompt |
| B1.3 | MEM-06: Private Notes | Verify notes persist locally and are not shared | 1. Create private note as Account A<br>2. Restart app<br>3. Verify note persists<br>4. Verify note NOT visible to Account B | Screenshots before/after restart, Account B notes tab | Note persists, not visible to partner |

### B2 — Two Android Devices Required (BLOCKED until second device available)

| # | Action | Why Needed | Steps | Evidence Required | PASS Criteria |
|---|--------|------------|-------|-------------------|---------------|
| B2.1 | CHAT-06: Realtime Message Delivery | Verify bidirectional realtime chat | 1. Sign in as Account A on Device 1, Account B on Device 2<br>2. Open chat on both<br>3. Send messages both directions<br>4. Verify < 3 second delivery | Screenshots of chat on both devices | Messages sync bidirectionally < 3 sec |
| B2.2 | LOC-06: Location Sharing | Verify map-based location sharing | 1. Enable sharing on Device 1<br>2. Verify Device A marker appears on Device 2 map<br>3. Move Device 1, verify marker updates | Screenshots of map on both devices | Marker appears, moves with device |
| B2.3 | LOC-07: Location Expiry | Verify location expires after 5 minutes | 1. Stop sharing<br>2. Wait 5 minutes<br>3. Verify location no longer current on partner device | Screenshots before/after expiry | Expired rows hidden via RLS |

**Prerequisite for B2.2/B2.3:** Google Maps API key must be configured first (see B3).

### B3 — Google Cloud Account Access Required

| # | Action | Why Needed | Steps | Evidence Required | PASS Criteria |
|---|--------|------------|-------|-------------------|---------------|
| B3.1 | Rotate exposed Google Maps API key | Key found in Git history (6 commits) — considered COMPROMISED | 1. Go to Google Cloud Console<br>2. Rotate/revoke the old key<br>3. Create new Android API key | Key rotated in GCP | Old key revoked, new key active |
| B3.2 | Configure new Maps API key locally | Map tiles won't render without valid key | 1. Add real key to `android/local.properties`: `GOOGLE_MAPS_API_KEY=<your_key>`<br>2. Do NOT commit local.properties (gitignored)<br>3. Restrict key to package `com.example.together` with SHA-1 fingerprint | local.properties updated locally | Key present, not committed |
| B3.3 | Enable Maps SDK for Android | Required for map tile rendering | 1. Enable Maps SDK for Android in GCP<br>2. Enable Maps JavaScript API (for web) | APIs enabled in GCP | Maps APIs active |

### B4 — Git History Security (RECOMMENDED, not blocking)

| # | Action | Why Needed | Steps | Evidence Required | PASS Criteria |
|---|--------|------------|-------|-------------------|---------------|
| B4.1 | Review exposed key in Git history | Key found in 6 commits: 8374cc3, a1be2c2, 68437e9, 7d93426, 0ebf6cc, c56cb78 | 1. Assume key is compromised<br>2. Rotate key (see B3.1)<br>3. Consider history cleanup (separate approval) | Key rotated in GCP | Old key no longer valid |

---

## Part C — Tests Requiring Physical Devices

| Test | Device(s) | Status | Blocker |
|------|-----------|--------|---------|
| AUTH-07 Session Restart | Device 1 only | READY | None — Samsung SM-X205 connected |
| MEM-06 Private Notes | Device 1 (partner isolation needs Device 2 or Supabase query) | READY | None — Device 1 connected |
| CHAT-06 Realtime Delivery | Devices 1 + 2 | BLOCKED | Second device not available |
| LOC-06 Location Sharing | Devices 1 + 2 | BLOCKED | Second device + Maps API key |
| LOC-07 Location Expiry | Devices 1 + 2 | BLOCKED | Second device + Maps API key |

---

## Part D — Contradictory or Outdated Report Findings

| Report | Outdated Claim | Correction |
|--------|---------------|------------|
| docs/TOGETHER_PRIVATE_APK_RELEASE_REPORT.md | "keystore missing — BLOCKED" | Keystore recovered at `android/together-upload-key.jks`, verified |
| docs/TOGETHER_FINAL_KEY_RECOVERY_AUDIT.md | "keystore not found — BLOCKED" | Keystore recovered, SHA-256 verified |
| docs/TOGETHER_GOOGLE_MAPS_VERIFICATION.md | "keystore missing — PARTIAL" | Keystore exists, signing verified |

These reports should be considered superseded by `docs/TOGETHER_KEYSTORE_SIGNING_VERIFICATION.md` and `docs/TOGETHER_FINAL_PRIVATE_RELEASE_READINESS_REPORT.md`.

---

## Part E — Execution Order (Recommended)

1. **B1.1** — Connect device, install APK (no prerequisites)
2. **B1.2** — AUTH-07 session restart (depends on B1.1)
3. **B1.3** — MEM-06 private notes (depends on B1.1)
4. **B3.1** — Rotate exposed Maps API key in GCP (can be done anytime)
5. **B3.2** — Configure Maps API key in local.properties (depends on B3.1)
6. **B2.1** — CHAT-06 (requires second device)
7. **B2.2** — LOC-06 (requires second device + B3.2)
8. **B2.3** — LOC-07 (requires second device + B3.2)
9. **B4.1** — Git history review (recommended after B3.1)

---

## Part F — Final Verdict

**PRIVATE APK READY FOR MANUAL QA**

The APK is built, signed, and verified. Single-device QA (AUTH-07, MEM-06) can proceed immediately with the connected Samsung SM-X205. Two-device QA and Maps functionality require additional resources (second device, Maps API key). Do not claim production readiness until device QA is completed.
