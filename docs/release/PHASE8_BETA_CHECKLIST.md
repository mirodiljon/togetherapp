# Phase 8 Beta Checklist — Together V2 Closed Beta

## Flutter Code Quality Gates

| Item | Status | Evidence |
|------|--------|----------|
| flutter analyze: 0 errors | PASS | 0 errors, 15 warnings, 5 infos (all cosmetic/pre-existing) |
| flutter test: passing | PASS | 102/102 passed, 0 failed |
| flutter build web --release | PASS | build/web generated successfully |
| flutter build apk --debug | PASS | app-debug.apk generated successfully |
| Welcome Screen crash fixed | PASS | MediaQuery removed from initState |
| Logo asset fixed | PASS | Image.asset replaced with Container+Icon |

## Backend Security (Code Verification Only)

| Item | Status | Evidence |
|------|--------|----------|
| RLS enabled on all 12 tables | PASS (code) | Canonical baseline migration |
| Two-member couple limit | PASS (code) | enforce_two_active_couple_members() trigger with FOR UPDATE |
| Advisory locks in pairing RPCs | PASS (code) | pg_advisory_xact_lock in create_pair_invite, request_pairing, approve_pair_request |
| Storage buckets private | PASS (code) | avatars, chat-attachments, memories all public=FALSE |
| Path traversal protection | PASS (code) | cardinality(storage.foldername(name)) = 1 on all policies |
| No service_role keys in Flutter | PASS (code) | supabase_config.dart uses String.fromEnvironment() |
| Security patch migration created | PASS | 20261106040000_security_patch_rls_hardening.sql |

## Backend Security (NOT EXECUTED)

| Item | Status | Reason |
|------|--------|--------|
| RLS authorization tests | BLOCKED | No local Supabase instance |
| SECURITY DEFINER tests | BLOCKED | No local Supabase instance |
| Storage policy tests | BLOCKED | No local Supabase instance |
| Migration applied to test DB | BLOCKED | No local Supabase instance |

## Integration Tests (NOT EXECUTED)

| Category | Count | Status |
|----------|-------|--------|
| Authentication | 10 | BLOCKED |
| Pairing | 10 | BLOCKED |
| Chat | 8 | BLOCKED |
| Memories & Notes | 7 | BLOCKED |
| Location | 7 | BLOCKED |
| Logout/Account | 4 | BLOCKED |
| **Total** | **46** | **BLOCKED** |

## Google Maps Configuration

| Item | Status |
|------|--------|
| No hardcoded API keys | PASS — all use env vars/build placeholders |
| Web error handling for missing key | PASS — shows Uzbek error message |
| Android placeholder | PASS — ${GOOGLE_MAPS_API_KEY} in AndroidManifest |
| API key configured for web | PENDING — requires --dart-define=GOOGLE_MAPS_API_KEY=... |

## Privacy & Compliance

| Item | Status |
|------|--------|
| Privacy Policy draft | Created — docs/integration/PRIVACY_POLICY_DRAFT.md |
| Terms of Service draft | Created — docs/integration/TERMS_OF_SERVICE_DRAFT.md |
| Legal review | PENDING — not reviewed by counsel |

## Release Decision

**CLOSED BETA READY (conditional)**

All Flutter code quality gates pass. Security architecture is verified through code inspection. However, database-level security testing and integration testing cannot be executed without Docker/local Supabase.

### Conditions for CLOSED BETA Release

1. ? Install Docker Desktop and start local Supabase
2. ? Execute 47 security tests against local Supabase
3. ? Execute 46 integration scenarios against local Supabase
4. ? Configure GOOGLE_MAPS_API_KEY for web maps
5. ? Legal review of Privacy Policy and Terms of Service

### Conditions for OPEN BETA / PRODUCTION

All CLOSED BETA conditions plus:
- Security tests all PASS
- Integration tests all PASS
- No P0/P1 blockers remaining

## Next Actions (Priority Order)

1. Install Docker Desktop manually (administrator privileges required)
2. Run `supabase start` to initialize local Supabase
3. Apply canonical migrations locally
4. Execute 47 security tests
5. Execute 46 integration scenarios
6. Configure GOOGLE_MAPS_API_KEY for web
7. Legal review of Privacy Policy and Terms of Service
