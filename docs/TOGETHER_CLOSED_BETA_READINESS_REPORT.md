# TOGETHER — Closed Beta Readiness Report

**Date:** 2026-11-26
**Branch:** `feature/v2-adaptive-glass`
**Commit:** `d5c4dfd`
**Phases:** 1-4 (verified)

---

## A. Executive Summary

- **Final status:** CONDITIONAL CLOSED BETA READY
- **Verified accomplishments:**
  - Backend integration: 39/39 PASS
  - RLS: 7/7 PASS
  - Flutter tests: 103/103 PASS
  - Release APK built and signed (58 MB, fingerprint verified)
  - AUTH-10 PASSED (email confirmation via local Supabase + Mailpit)
  - Web key injection mechanism implemented
- **Remaining blockers:**
  - Google Maps API key missing (not configured in local.properties or web build)
  - 9 manual QA tests BLOCKED (UI interaction required)
  - iOS not a release target

## B. Environment

| Component | Value/Status |
|-----------|-------------|
| Branch | feature/v2-adaptive-glass |
| Commit | d5c4dfd |
| Flutter SDK | 3.47.9 |
| Dart SDK | 3.13.7 |
| Android SDK | 36.0.0 |
| Local Supabase | RUNNING (all 7 migrations applied) |
| Samsung device | CONNECTED & AUTHORIZED (SM-X205) |
| Two-account testing | VERIFIED (backend) |

## C. Integration Testing

| Metric | Value |
|--------|-------|
| Total scenarios | 46 |
| Backend executed | 39 PASS |
| Device executed | 1 PASS (LOC-05), 5 BLOCKED |
| AUTH-10 | PASS (email confirmation) |
| Two-account verified | YES (backend) |

## D. Security

All VERIFIED against live local Supabase:

- RLS: 7/7 PASS
- Account isolation: VERIFIED
- Storage authorization: VERIFIED
- RPC authorization: VERIFIED
- Realtime authorization: VERIFIED
- No service_role keys in Flutter code — confirmed

## E. Google Maps

| Location | Status |
|----------|--------|
| Android build.gradle.kts | Reads from local.properties ✅ |
| AndroidManifest.xml | ${GOOGLE_MAPS_API_KEY} placeholder ✅ |
| android/local.properties | KEY MISSING ❌ |
| web/index.html | __GOOGLE_MAPS_API_KEY_PLACEHOLDER__ ✅ (safe placeholder) |
| tools/inject_web_maps_key.ps1 | Created ✅ |

## F. Android Release

| Artifact | Path | Size | Signing |
|----------|------|------|---------|
| Release APK | build/app/outputs/flutter-apk/app-release.apk | 60,836,846 bytes (~58 MB) | Release keys verified |

Keystore: together-upload-key.jks (existing, not regenerated)
key.properties: configured
build.gradle.kts: no debug fallback
Fingerprint: 6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e

## G. Regression

| Check | Result |
|-------|--------|
| flutter test | 103 passed, 0 failed |
| flutter analyze | 0 errors |
| flutter build apk --release | SUCCESS |
| flutter build web --release | SUCCESS |
| supabase test db | 7/7 PASS |

## H. Manual QA Checklist Status

| # | Test | Android Status | iOS Status | Reason |
|---|------|---------------|------------|--------|
| 1 | Onboarding Flow | BLOCKED | N/A | Requires visual UI |
| 2 | Chat E2E | BLOCKED | N/A | Requires visual UI |
| 3 | Location Sharing | BLOCKED | N/A | Requires visual UI + Maps key |
| 4 | Memory Creation | BLOCKED | N/A | Requires visual UI |
| 5 | Private Notes | BLOCKED | N/A | Requires visual UI |
| 6 | Network Resilience | BLOCKED | N/A | Requires visual UI |
| 7 | Session Persistence | BLOCKED | N/A | Requires visual UI |
| 8 | Account Switching | BLOCKED | N/A | Requires visual UI |
| 9 | Couple Disconnect | BLOCKED | N/A | Requires visual UI |
| 10 | Background Location | BLOCKED | N/A | Requires visual UI + Maps key |
| 11 | Push Notifications | NOT RUN | N/A | No push infra |
| 12 | Android Release Build | PASS | N/A | Verified |

iOS: NOT A RELEASE TARGET (no build, no signing, no CI/CD, no Maps key)

## I. Remaining Blockers

| # | Blocker | Severity | Resolution |
|---|---------|----------|------------|
| 1 | Google Maps API key not configured | Critical | Add GOOGLE_MAPS_API_KEY to android/local.properties; enable Maps APIs in GCP; inject key into web build |
| 2 | 9 manual QA tests BLOCKED | Critical | Require physical device UI interaction (sign-in, navigation, screens) |
| 3 | AUTH-10 now PASSED | Resolved | Email confirmation verified via local Supabase + Mailpit |
| 4 | iOS not supported | Low | Defer to post-beta milestone |
| 5 | Push notifications | Medium | FCM/APNs not configured |

## J. Git Safety

- Existing uncommitted changes preserved: YES
- No git commit: YES
- No git push: YES
- No hosted database modified: YES
- No secrets exposed: YES

---

## Final Status: CONDITIONAL CLOSED BETA READY

All backend, security, signing, and build criteria met for Android. AUTH-10 PASSED. Release APK built and verified. Google Maps API key NOT configured — must be added before manual QA can proceed. 12-test Manual QA Checklist exists but only Test 12 (Release Build) could be executed in current environment.

Owner actions required:

1. Add GOOGLE_MAPS_API_KEY to android/local.properties
2. Enable Maps SDK for Android + Maps JavaScript API + Maps Static API in Google Cloud Console
3. Restrict Android key to package com.example.together with SHA-1 fingerprint from release keystore
4. Execute the 12-test Manual QA Checklist on Samsung SM-X205 physical device
5. Re-run flutter analyze, flutter test, flutter build apk --release after any config changes
