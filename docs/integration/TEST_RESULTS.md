# Test Results — Together V2 Beta

## Flutter Analyze

| Metric | Result |
|--------|--------|
| Errors | 0 |
| Warnings | 11 |
| Infos | 7 |
| Total Issues | 18 (all pre-existing, cosmetic) |
| Blocking | No |

Warnings: unused local variables, unused fields, unreachable switch default, unnecessary null comparisons, unnecessary imports.
Infos: unnecessary imports, null-aware operator suggestions, sort child properties last.

## Flutter Test

| Metric | Result |
|--------|--------|
| Tests Passed | 1 |
| Tests Failed | 0 |
| Total | 1 |

Test file: `test/widget_test.dart` — smoke test renders MaterialApp with "Together" text.

OpenCode test files integrated (not yet run due to environment constraints):
- test/opencode/auth_error_handling_test.dart
- test/opencode/auth_null_safety_test.dart
- test/opencode/logout_and_session_test.dart
- test/opencode/network_resilience_test.dart
- test/opencode/pairing_concurrency_test.dart
- test/opencode/pairing_race_condition_test.dart
- test/opencode/pairing_validation_test.dart
- test/opencode/profile_validation_test.dart
- test/opencode/session_lifecycle_test.dart

## Flutter Build — Web Release

| Metric | Result |
|--------|--------|
| Status | SUCCESS |
| Output | build/web |
| Errors | 0 |
| Warnings | Font tree-shaking (informational only) |

## Flutter Build — Android Debug APK

| Metric | Result |
|--------|--------|
| Status | SUCCESS |
| Output | build/app/outputs/flutter-apk/app-debug.apk |
| Errors | 0 |
| Warnings | Gradle native access warnings (informational only) |

## Backend Tests

| Test Type | Status | Reason |
|-----------|--------|--------|
| RLS SQL test (test_rls_security.sql) | NOT RUN | No local Supabase instance available |
| Pairing concurrency tests | NOT RUN | No local Supabase instance available |
| Storage policy tests | NOT RUN | No local Supabase instance available |
| Edge Function tests | NOT RUN | No Edge Functions in canonical baseline |

## Integration Test Readiness

46 planned integration scenarios across 6 areas:

| Area | Scenarios | Status |
|------|-----------|--------|
| Authentication | Register, login, logout, password reset | NOT RUN (needs live Supabase) |
| Pairing | Create invite, join request, accept, decline, disconnect | NOT RUN (needs live Supabase) |
| Chat | Send, receive, realtime, read receipt, media | NOT RUN (needs live Supabase) |
| Memories | Upload, view, favorite, delete | NOT RUN (needs live Supabase) |
| Notes | Create, edit, view | NOT RUN (needs live Supabase) |
| Location | Start, stop, realtime, stale, permission denial | NOT RUN (needs live Supabase) |

## Platform-Specific Limitations

- **Web**: Location updates only while browser tab is open; no reliable background tracking after closure
- **Android**: Background location requires `LocationPermission.always` and visible persistent notification
- **iOS**: Platform-specific background limitations documented but not tested
