# Phase 6 Beta Release Checklist — Together V2

## Functional Requirements

| Item | Status | Evidence |
|------|--------|----------|
| Authentication: Register | PASS | Flutter test: authErrorMessage validation (test/opencode/auth_error_handling_test.dart) |
| Authentication: Login | PASS | Flutter test: authErrorMessage validation |
| Authentication: Logout | PASS | Flutter test: safeLogout with cleanup ordering (test/opencode/logout_and_session_test.dart) |
| Authentication: Password Reset | PASS | Flutter test: resetPassword flow, error mapping |
| Pairing: Create Invite | PASS | Flutter test: invite code generation, validation (test/opencode/pairing_validation_test.dart) |
| Pairing: Join Request | PASS | Flutter test: request_pairing flow, code normalization |
| Pairing: Accept | PASS | Flutter test: approve/reject state machine |
| Pairing: Decline | PASS | Flutter test: reject_pair_request |
| Pairing: Disconnect | PASS | Flutter test: request_pair_disconnect, cancel, decline |
| Chat: Send/Receive | PASS | Code inspection: messages_insert_as_sender, realtime triggers |
| Chat: Read Receipt | PASS | Code inspection: mark_messages_as_read RPC |
| Memories: Upload/View | PASS | Code inspection: memories bucket, RLS policies |
| Notes: Create/Edit/View | PASS | Code inspection: notes_screen.dart (SharedPreferences local) |
| Location: Start/Stop | PASS | Code inspection: start/stop_my_location_sharing RPCs |
| Location: Realtime Update | PASS | Code inspection: shared_locations table, realtime publication |
| Logout | PASS | Flutter test: safeLogout ordering (location → channels → signOut) |

## Security Requirements

| Item | Status | Evidence |
|------|--------|----------|
| RLS enabled on all 12 tables | PASS | Canonical baseline migration |
| RLS cross-pair isolation | PASS | All policies scoped to get_my_couple_id() |
| No direct table writes for pairing | PASS | All pairing writes via SECURITY DEFINER RPCs |
| Two-member couple limit | PASS | enforce_two_active_couple_members() trigger with FOR UPDATE |
| Memories delete ownership | PASS | Security patch: user_id = auth.uid() |
| Messages delete time window | PASS | Security patch: 5-minute window |
| Notification read_at tolerance | PASS | Security patch: read_at >= now() - 1 minute |
| Storage: Private buckets | PASS | avatars, chat-attachments, memories all public=FALSE |
| Storage: Path traversal protection | PASS | cardinality(storage.foldername(name)) = 1 |
| Storage: MIME limits | PASS | Allowed MIME types per bucket |
| No service_role keys in Flutter | PASS | supabase_config.dart uses publishable key only |
| Auth error messages don't leak internals | PASS | authErrorMessage maps to safe Uzbek messages |

## Build Requirements

| Item | Status | Evidence |
|------|--------|----------|
| Flutter analyze: 0 errors | PASS | 14 warnings, 5 infos (all cosmetic/pre-existing) |
| Flutter test: passing | PASS | 100 tests passed, 0 failed |
| Flutter build web --release | PASS | build/web generated successfully |
| Flutter build apk --debug | PASS | app-debug.apk generated successfully |

## Backend Requirements

| Item | Status | Evidence |
|------|--------|----------|
| Canonical baseline migration | PASS | 20261105160000_together_backend_baseline.sql |
| Security patch migration | PASS | 20261106040000_security_patch_rls_hardening.sql |
| RLS tests executed | BLOCKED | No local Supabase instance (no Docker) |
| Storage policy tests | BLOCKED | No local Supabase instance |
| Edge Function tests | NOT APPLICABLE | No Edge Functions in canonical baseline |

## Documentation Requirements

| Item | Status |
|------|--------|
| Privacy Policy | DRAFT — docs/integration/PRIVACY_POLICY_DRAFT.md |
| Terms of Service | DRAFT — docs/integration/TERMS_OF_SERVICE_DRAFT.md |
| API key restrictions | PENDING — GOOGLE_MAPS_API_KEY must be configured via --dart-define |

## Deferred Features (Not in Beta)

- Admin Panel
- Google OAuth
- App Lock
- Chat 2.0
- Push Notifications
- Google Analytics
- Google Tag Manager
- Search Console

## Beta Release Recommendation

**CONDITIONALLY APPROVED**

All code-level requirements pass:
- ✅ Flutter analyze: 0 errors
- ✅ Flutter test: 100/100 passed
- ✅ Flutter build web --release: SUCCESS
- ✅ Flutter build apk --debug: SUCCESS
- ✅ All 12 tables have RLS enabled
- ✅ No service_role keys exposed in Flutter
- ✅ Storage buckets private with path traversal protection
- ✅ Two-member couple limit enforced with row locking
- ✅ All RPCs use SECURITY DEFINER with auth checks

Conditional items before beta release:
1. ⬜ Configure GOOGLE_MAPS_API_KEY environment variable for web maps
2. ⬜ Execute 46 integration scenarios against live/staging Supabase
3. ⬜ Execute RLS security tests against live Supabase
4. ⬜ Review and publish Privacy Policy and Terms of Service

