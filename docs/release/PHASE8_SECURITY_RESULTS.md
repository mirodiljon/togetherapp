# Phase 8 Security Results — Together V2

## Security Test Execution Status

**All 47 security tests are BLOCKED** — Docker Desktop is not installed, so a local Supabase instance cannot be started. Supabase CLI v3.0.0 is available but requires Docker to run `supabase start`.

## Security Patches Applied (in source)

The security patch migration `supabase/migrations/20261106040000_security_patch_rls_hardening.sql` fixes three RLS policy weaknesses:

| ID | Severity | Issue | Fix |
|----|----------|-------|-----|
| SEC-01 | P1 | Memories DELETE — any member can delete any memory | Added `user_id = auth.uid()` ownership check |
| SEC-02 | P1 | Messages DELETE — no time window for hard delete | Added `created_at >= now() - INTERVAL '5 minutes'` |
| SEC-03 | P2 | Notification read_at — arbitrary timestamps allowed | Changed to `read_at >= now() - INTERVAL '1 minute'` |

## RLS Test Matrix (47 tests — all BLOCKED)

| Category | Tests | Status | Reason |
|----------|-------|--------|--------|
| RLS table authorization | 26 | BLOCKED | No local Supabase instance |
| SECURITY DEFINER functions | 6 | BLOCKED | No local Supabase instance |
| Storage bucket policies | 15 | BLOCKED | No local Supabase instance |

### Tests That Cannot Be Executed

**RLS Authorization** — Verify User A/B/C isolation:
- User A cannot read User C's private couple data
- User C cannot update/delete User A's data
- Users cannot spoof another identity
- Unauthenticated access fails appropriately

**SECURITY DEFINER Functions** — Verify authorization:
- partner_presence_summary requires auth + verified partner
- approve_pair_request uses advisory locking + two-member limit
- finalize_pair_disconnect requires service_role
- Function search_path is safe
- Invalid inputs handled safely

**Storage Policies** — Verify bucket isolation:
- avatars: private, user/partner access only
- chat-attachments: private, couple-scoped access
- memories: private, couple-scoped access
- MIME and size limits enforced
- Path traversal prevention (cardinality = 1)

## Security Architecture Verification (Code Inspection Only)

| Item | Verification | Status |
|------|--------------|--------|
| RLS enabled on all 12 tables | Code inspection | ✅ Verified |
| REVOKE ALL from PUBLIC/anon/authenticated | Code inspection | ✅ Verified |
| Selective GRANTs per table | Code inspection | ✅ Verified |
| All RPCs use SECURITY DEFINER | Code inspection | ✅ Verified |
| All RPCs revoked from PUBLIC/anon | Code inspection | ✅ Verified |
| Two-member couple limit trigger | Code inspection | ✅ Verified |
| Advisory locks in pairing RPCs | Code inspection | ✅ Verified |
| Storage buckets private | Code inspection | ✅ Verified |
| Path traversal protection (cardinality=1) | Code inspection | ✅ Verified |
| No service_role keys in Flutter | Code inspection | ✅ Verified |

**Note:** Code inspection confirms the security architecture is correctly designed, but cannot verify runtime enforcement without executing against a live Supabase instance.

## Prerequisites for Security Testing

1. Install Docker Desktop (administrator approval required)
2. Run `supabase start` to initialize local Supabase
3. Apply canonical migrations (`20261105160000` baseline + `20261106040000` security patch)
4. Create synthetic test accounts (User A, User B, User C)
5. Execute all 47 security tests against local instance
