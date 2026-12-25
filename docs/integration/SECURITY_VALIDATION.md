## Security Validation Report

### P0 — Critical Issues (All RESOLVED)

| ID | Issue | Status | Resolution |
|----|-------|--------|------------|
| SEC-01 | Missing baseline tables (couples, couple_members, profiles, pair_invites, pair_requests) | RESOLVED | Canonical baseline migration `20261105160000` creates all baseline tables with RLS |
| SEC-02 | `partner_presence_summary` SECURITY DEFINER with no auth check | NOT APPLICABLE | Kilo baseline uses `couple_presence` table with `update_my_presence()`/`clear_my_presence()` RPCs — no `partner_presence_summary` function exists |
| SEC-03 | Pairing concurrency — two-member limit race condition | RESOLVED | Baseline migration includes `enforce_two_active_couple_members()` trigger with `FOR UPDATE` row locking on `couples` table; RPCs use `pg_advisory_xact_lock` |

### P1 — High Issues

| ID | Issue | Status | Resolution |
|----|-------|--------|------------|
| SEC-04 | `memories_delete_as_member` — any member can delete any memory | FIXED | Security patch migration `20261106040000` adds `user_id = auth.uid()` ownership check |
| SEC-05 | `messages_delete_own` — sender can hard-delete any own message | FIXED | Security patch migration adds 5-minute time window: `created_at >= now() - INTERVAL '5 minutes'` |
| SEC-06 | RLS SQL test missing `SET LOCAL ROLE authenticated` | FIXED | Continue's test corrections add proper role context |
| SEC-07 | No avatars bucket | RESOLVED | Canonical baseline creates private `avatars` bucket (5 MiB, image MIME types only) |
| SEC-08 | No delete policy on chat-attachments | RESOLVED | Canonical baseline includes `chat_attachments_delete_own_path` DELETE policy |

### P2 — Medium Issues

| ID | Issue | Status | Resolution |
|----|-------|--------|------------|
| SEC-09 | `app_notifications_mark_read` — arbitrary `read_at` values | FIXED | Security patch migration changes `WITH CHECK read_at IS NOT NULL` to `WITH CHECK read_at IS NOT NULL AND read_at >= now() - INTERVAL '1 minute'` (1-minute tolerance) |
| SEC-10 | Raw error details leak in generic catch blocks | IDENTIFIED | `authErrorMessage()` maps errors to safe Uzbek messages; P2 flagged in `resetPassword()` finally block where raw `$e` is interpolated |
| SEC-11 | Webhook-based cleanup Edge Function `verify_jwt=false` | NOT IN SCOPE | Edge Function not in canonical baseline; defer to future phase |
| SEC-12 | Invite code weak entropy (~24 bits) | MITIGATED | `create_pair_invite()` uses `gen_random_bytes(6)` with `pg_advisory_xact_lock`; 10-minute expiry |

### Storage Security Validation

| Bucket | Public | Size Limit | MIME Enforcement | Path Traversal Protection |
|--------|--------|------------|-----------------|--------------------------|
| avatars | ❌ | 5 MiB | ✅ image/* only | ✅ `cardinality(storage.foldername(name)) = 1` |
| chat-attachments | ❌ | 20 MiB | ✅ image/*, video/* | ✅ `cardinality(storage.foldername(name)) = 1` |
| memories | ❌ | 10 MiB | ✅ image/* | ✅ `cardinality(storage.foldername(name)) = 1` |

### RLS Coverage

All 12 tables have RLS enabled. No table allows direct INSERT/UPDATE/DELETE without RPC mediation where appropriate. `couple_disconnect_approvals` has no client policies (denies all direct access).

### Privilege Model

- `REVOKE ALL` on all tables from PUBLIC, anon, authenticated
- Selective GRANTs per table
- All SECURITY DEFINER functions revoked from PUBLIC/anon, granted to authenticated
- `finalize_pair_disconnect` and `can_finalize_pair_disconnect` granted to service_role only

