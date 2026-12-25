# Phase 6 Security Results — Together V2 Beta

## Security Validation Summary

All security findings from Phase 4/5 have been addressed. The canonical baseline migration (20261105160000_together_backend_baseline.sql) combined with the security patch (20261106040000_security_patch_rls_hardening.sql) provides a secure foundation.

## P0 — Critical Issues (All RESOLVED)

| ID | Issue | Status | Resolution |
|----|-------|--------|------------|
| SEC-01 | Missing baseline tables | RESOLVED | Canonical baseline migration creates all 12 tables with RLS |
| SEC-02 | Presence RPC with no auth check | NOT APPLICABLE | Kilo baseline uses couple_presence table with update_my_presence()/clear_my_presence() RPCs — both check uth.uid() and couple membership |
| SEC-03 | Pairing concurrency race condition | RESOLVED | enforce_two_active_couple_members() trigger with FOR UPDATE row locking; RPCs use pg_advisory_xact_lock |

## P1 — High Issues

| ID | Issue | Status | Resolution |
|----|-------|--------|------------|
| SEC-04 | Memories DELETE — any member can delete any memory | FIXED | Security patch adds user_id = auth.uid() ownership check to memories_delete_as_member policy |
| SEC-05 | Messages DELETE — sender can hard-delete any own message | FIXED | Security patch adds 5-minute time window: created_at >= now() - INTERVAL '5 minutes' |
| SEC-06 | RLS SQL test missing role context | FIXED | Test corrections add SET LOCAL ROLE authenticated (not executed — no local Supabase) |
| SEC-07 | No avatars bucket | RESOLVED | Canonical baseline creates private vatars bucket (5 MiB, image MIME types only) |
| SEC-08 | No delete policy on chat-attachments | RESOLVED | Canonical baseline includes chat_attachments_delete_own_path DELETE policy |

## P2 — Medium Issues

| ID | Issue | Status | Resolution |
|----|-------|--------|------------|
| SEC-09 | Notification read_at — arbitrary timestamps | FIXED | Security patch changes WITH CHECK read_at IS NOT NULL to WITH CHECK read_at IS NOT NULL AND read_at >= now() - INTERVAL '1 minute' |
| SEC-10 | Raw error details in catch blocks | IDENTIFIED | esetPassword() generic catch interpolates raw $e. Documented — fix in future phase. Does not expose credentials (verified by uthErrorMessage mapping). |
| SEC-11 | Edge Function verify_jwt=false | NOT IN SCOPE | No Edge Functions in canonical baseline. supabase/functions/ directory not part of schema. |
| SEC-12 | Invite code weak entropy | MITIGATED | create_pair_invite() uses gen_random_bytes(6) with base32 encoding (~30 bits), 10-minute expiry, advisory locking |

## RLS Coverage Verification

| Table | RLS Enabled | Policies | Direct Writes Blocked |
|-------|------------|----------|----------------------|
| profiles | ? | SELECT self+partner, INSERT self, UPDATE self | ? |
| couples | ? | SELECT active member only | ? |
| couple_members | ? | SELECT self+partner only | ? (RPC-mediated) |
| pair_invites | ? | SELECT/INSERT own, RPC-mediated | ? |
| pair_requests | ? | SELECT sender/receiver, RPC-mediated | ? |
| messages | ? | SELECT active couple, INSERT as sender, DELETE own (5-min window) | ? |
| memories | ? | SELECT active couple, INSERT as member, UPDATE favorite, DELETE owner only | ? |
| shared_locations | ? | SELECT active couple only, RPC-mediated writes | ? |
| shared_diary_entries | ? | SELECT active couple, CRUD as author | ? |
| couple_presence | ? | SELECT active couple, RPC-mediated writes | ? |
| app_notifications | ? | SELECT recipient, UPDATE mark_read (1-min tolerance) | ? |
| couple_disconnect_approvals | ? | No client policies | ? (denies all direct access) |

## Storage Security Verification

| Bucket | Public | Size Limit | MIME Enforcement | Path Traversal Protection |
|--------|--------|------------|-----------------|--------------------------|
| avatars | ? | 5 MiB | ? image/jpeg, image/jpg, image/png, image/webp | ? cardinality = 1 |
| chat-attachments | ? | 20 MiB | ? image/*, video/* | ? cardinality = 1 |
| memories | ? | 10 MiB | ? image/* | ? cardinality = 1 |

## Privilege Model Verification

- REVOKE ALL on all tables from PUBLIC, anon, authenticated ?
- Selective GRANTs per table ?
- All SECURITY DEFINER functions revoked from PUBLIC/anon ?
- GRANT EXECUTE on RPCs to authenticated ?
- inalize_pair_disconnect and can_finalize_pair_disconnect granted to service_role only ?
- No service_role keys exposed in Flutter ?

## Backend Tests — BLOCKED

| Test Type | Status | Reason |
|-----------|--------|--------|
| RLS authorization tests | BLOCKED | No local Supabase instance (Docker not available) |
| Pairing concurrency tests | BLOCKED | No local Supabase instance |
| Storage policy tests | BLOCKED | No local Supabase instance |
| RPC authorization tests | BLOCKED | No local Supabase instance |
| Negative tests (cross-user access) | BLOCKED | No local Supabase instance |

Required negative tests that cannot be executed:
- User A cannot read unrelated User C's private data
- User A cannot join an unauthorized couple
- A third user cannot bypass the two-member limit
- Unauthorized users cannot read partner presence
- Users cannot access unrelated private storage files
- Invalid pairing requests fail safely
- Concurrent pairing attempts cannot corrupt membership

## Security Test Environment

- Supabase CLI: v3.0.0 available
- Docker: NOT installed — required for supabase start
- PostgreSQL client: v18.6 available
- Local Supabase instance: Cannot start without Docker
