# RLS Security Audit — Phase C

**App:** Together (Flutter + Supabase)  
**Scope:** Row Level Security (RLS) over Supabase PostgreSQL  
**Baseline migration:** `supabase/migrations/20261105160000_together_backend_baseline.sql`  
**Status:** Read-only documentation — no source code was modified  
**Classification key:** CONFIRMED = verified against baseline schema/policies; LIKELY = strongly indicated but requires runtime verification; UNVERIFIED = not confirmed by available artifacts

---

## Executive Summary

Twelve tables have RLS enabled: `profiles`, `couples`, `couple_members`, `pair_invites`, `pair_requests`, `messages`, `memories`, `shared_locations`, `shared_diary_entries`, `couple_presence`, `app_notifications`, `couple_disconnect_approvals`.

Overall posture is largely least-privilege with RPC-only write paths for several tables. However, three confirmed findings were identified:

- **P1** `messages_delete_own`: sender can hard-delete any own message from couple history, even after the partner read it; no time window or soft-delete enforcement.
- **P1** `memories_delete_as_member`: any couple member can delete any memory; no `user_id = auth.uid()` ownership check, so a partner can delete the other's memories.
- **P2** `app_notifications_mark_read`: `WITH CHECK read_at IS NOT NULL` permits backdating/arbitrary `read_at` values.
- **P3** `chat_attachments_delete_own_path`: storage policy lets sender delete media referenced by messages, producing dangling `media_url` references.
- **P3** No storage cleanup on individual message/memory deletion leaves orphaned objects.

No P0 findings were confirmed. `couple_disconnect_approvals` has RLS enabled but no policies, correctly denying all client access.

---

## Classification Key

| Class | Meaning |
|---|---|
| CONFIRMED | Verified directly against the baseline migration SQL and RLS policies |
| LIKELY | Strongly indicated by schema/policy structure; requires runtime or code-path verification |
| UNVERIFIED | Not confirmed by available artifacts; treat as a gap to close |

---

## Table-by-table RLS Policy Review Matrix

| Table | RLS | Policies (SELECT / INSERT / UPDATE / DELETE) | Write path | Status | Notes |
|---|---|---|---|---|---|
| `profiles` | Enabled | SELECT self-or-partner / INSERT self / UPDATE self | Direct | CONFIRMED | Owner self-service only |
| `couples` | Enabled | SELECT active member only | Direct (read) | CONFIRMED | No client write policies |
| `couple_members` | Enabled | SELECT self-or-partner | RPC-only | CONFIRMED | No INSERT/UPDATE/DELETE policies |
| `pair_invites` | Enabled | (RPC-managed) | RPC-only | CONFIRMED | Invite lifecycle via functions |
| `pair_requests` | Enabled | SELECT sender-or-receiver | RPC-only | CONFIRMED | No INSERT/UPDATE/DELETE policies |
| `messages` | Enabled | SELECT active couple / INSERT as sender / DELETE own (sender_id = auth.uid()) | Direct | CONFIRMED | P1: hard-delete with no window |
| `memories` | Enabled | SELECT active couple / INSERT as member / UPDATE favorite only / DELETE as member | Direct | CONFIRMED | P1: any member deletes any memory |
| `shared_locations` | Enabled | SELECT active couple only | RPC-only | CONFIRMED | No direct write policies |
| `shared_diary_entries` | Enabled | SELECT active couple / INSERT/UPDATE/DELETE as author | Direct | CONFIRMED | Author-scoped ownership |
| `couple_presence` | Enabled | SELECT active couple only | RPC-only | CONFIRMED | No direct write policies |
| `app_notifications` | Enabled | SELECT recipient / UPDATE mark_read (WITH CHECK read_at IS NOT NULL) | Direct | CONFIRMED | P2: arbitrary read_at |
| `couple_disconnect_approvals` | Enabled | NONE | — | CONFIRMED | Denies all client access (correct) |

**Tables with RPC-only write posture:** `couple_members`, `pair_invites`, `pair_requests`, `shared_locations`, `couple_presence`.  
**Tables with direct client write paths:** `profiles`, `messages`, `memories`, `shared_diary_entries`, `app_notifications`.

---

## Severity Findings P0–P3

### P0 — Critical
No P0 findings confirmed.

### P1 — High

#### P1-1: messages_delete_own — hard-delete any own message from couple history (CONFIRMED)
- **Policy:** `messages` DELETE where `sender_id = auth.uid()`
- **Issue:** A sender can permanently hard-delete any message they authored at any time, even after the partner has read it. No time window, no soft-delete (`deleted_at` tombstone), and no partner-consent requirement.
- **Impact:** Destructive editing of shared couple conversation history; evidence/message loss irrecoverable.
- **Evidence:** Baseline migration `messages` DELETE policy, `sender_id = auth.uid()`.

#### P1-2: memories_delete_as_member — any member can delete any memory (CONFIRMED)
- **Policy:** `memories` DELETE as member (no `user_id = auth.uid()` ownership check)
- **Issue:** ANY couple member can delete ANY memory, including memories authored by their partner. No ownership enforcement on delete.
- **Impact:** Partner can delete the other user's memories unilaterally; shared diary content is not protected.
- **Evidence:** Baseline migration `memories` DELETE policy lacking `user_id = auth.uid()`; only `UPDATE` is restricted to `favorite`.

### P2 — Medium

#### P2-1: app_notifications_mark_read — WITH CHECK read_at IS NOT NULL allows arbitrary read_at (CONFIRMED)
- **Policy:** `app_notifications` UPDATE mark_read with `WITH CHECK read_at IS NOT NULL`
- **Issue:** The check only requires `read_at` to be non-null, not that it equals `now()` or be bounded. A recipient (or compromised client) can backdate or set arbitrary `read_at` values.
- **Impact:** Notification read-state integrity is not enforceable; read receipts can be forged/backdated.
- **Evidence:** Baseline migration `app_notifications` UPDATE policy `WITH CHECK read_at IS NOT NULL`.

### P3 — Low

#### P3-1: chat_attachments_delete_own_path storage policy (CONFIRMED/LIKELY)
- **Storage policy:** `chat_attachments_delete_own_path` lets sender delete media.
- **Issue:** Sender can delete media objects still referenced by `messages.media_url`, leaving dangling references in message rows.
- **Impact:** Broken media rendering in chat history; orphaned/deleted storage objects referenced from DB.
- **Classification:** CONFIRMED if policy exists in baseline; LIKELY pending storage-schema review.

#### P3-2: No storage cleanup on individual message/memory deletion (LIKELY)
- **Issue:** Deleting a `messages` row or `memories` row does not trigger removal of associated Supabase Storage objects. No deletion trigger or RPC cleanup path identified.
- **Impact:** Orphaned storage objects accumulate; storage leakage and dangling references.
- **Classification:** LIKELY — no cleanup trigger found in baseline migration; requires function/trigger review.

---

## Cross-cutting Observations

### Security definer functions
- Write paths for `couple_members`, `pair_invites`, `pair_requests`, `shared_locations`, and `couple_presence` are RPC-only. These are expected to run as security definer functions so service-role-checked mutations bypass restrictive RLS while keeping client tables read-only or tightly scoped.
- **UNVERIFIED:** Whether all RPC functions are declared `SECURITY DEFINER`, run under an appropriate role, and perform their own authorization checks independent of RLS. Confirm `pg_proc.prosecdef` and function bodies.

### Revoke/grant posture
- No explicit `REVOKE`/`GRANT` on tables found in baseline migration excerpt reviewed. Default Supabase behavior grants access via the `authenticated`/`anon` roles mediated by RLS.
- **UNVERIFIED:** Whether `anon` and `authenticated` roles have table-level privileges beyond what RLS allows, and whether `service_role` usage in Flutter is absent (required by security rules).
- Recommend auditing `information_schema.role_table_grants` and ensuring no direct table grants to `anon`/`authenticated` that bypass RLS.

### Realtime
- Tables carrying user-generated content (`messages`, `memories`, `shared_diary_entries`, `app_notifications`) likely subscribe via Supabase Realtime. Delete events broadcast to the couple channel could let a client observe or act on deletions by the partner.
- **UNVERIFIED:** Realtime publication/enable status per table and whether delete broadcasts are authorized.

### Storage
- `chat_attachments` bucket referenced by `messages.media_url`. Storage policies are separate from table RLS; confirm bucket-level `INSERT`/`SELECT`/`DELETE` policies align with couple membership and author ownership.

---

## Recommended Fixes

### P1-1: messages_delete_own
1. Replace hard-delete with soft-delete: add `deleted_at`/`deleted_by` columns; DELETE policy sets `deleted_at = now()` instead of removing the row, or restrict DELETE to a short time window (e.g., message created within `N` minutes and not yet read by partner).
2. Add a read-receipt check: disallow deletion once any partner has read the message (requires message read-tracking table).
3. Preserve tombstone in history so conversation integrity is maintained.

### P1-2: memories_delete_as_member
1. Add ownership check to DELETE policy: `user_id = auth.uid()` so only the author can delete their own memory.
2. Alternatively, require both members' consent (disconnect-approval style) to delete a shared memory.
3. Keep `UPDATE favorite only` as-is; it is correctly scoped.

### P2-1: app_notifications_mark_read
1. Tighten `WITH CHECK` to `read_at = now()` or `read_at >= created_at` and `read_at <= now()` to prevent backdating/future-dating.
2. Or make `read_at` server-set only via a security-definer RPC that marks notifications read, removing direct client UPDATE.

### P3-1 / P3-2: Storage cleanup
1. Restrict `chat_attachments_delete_own_path` so media referenced by an undeleted message cannot be deleted; or soft-delete storage objects.
2. Add a database trigger (security definer) or RPC cleanup step on `messages`/`memories` deletion that removes corresponding storage objects, or run an async orphaned-object garbage collector.
3. Add storage policy requiring couple membership + author ownership for DELETE on chat attachments.

### Cross-cutting
1. Audit all RPC functions: confirm `SECURITY DEFINER`, correct `search_path`, and internal authorization checks.
2. Run `information_schema.role_table_grants` audit; confirm no direct grants bypassing RLS.
3. Enable RLS on any new table by default; never disable RLS to make a feature work (project rule).
4. Keep `couple_disconnect_approvals` policy-less (deny-all) — do not add client write policies.
5. Add tests for: successful operations, unauthorized access, both connected users, offline/reconnect scenarios.

---

## Verification Checklist

- [ ] `profiles`: self SELECT/INSERT/UPDATE only; partner read confined; cross-user access denied
- [ ] `couples`: SELECT limited to active couple members; no client INSERT/UPDATE/DELETE
- [ ] `couple_members`: SELECT self-or-partner; no direct write policies; RPC-only confirmed
- [ ] `pair_requests`: SELECT sender-or-receiver; no direct write policies; RPC-only confirmed
- [ ] `messages`: INSERT restricted to sender (`sender_id = auth.uid()`); DELETE blocked after read / time window; soft-delete in place
- [ ] `memories`: DELETE requires `user_id = auth.uid()`; UPDATE limited to `favorite`; cross-member delete denied
- [ ] `shared_locations`: SELECT active couple only; RPC-only writes confirmed
- [ ] `shared_diary_entries`: SELECT active couple; INSERT/UPDATE/DELETE limited to author
- [ ] `couple_presence`: SELECT active couple only; no direct write policies; RPC-only confirmed
- [ ] `app_notifications`: SELECT recipient only; UPDATE mark_read with strict `read_at` bounds; no arbitrary read_at
- [ ] `couple_disconnect_approvals`: RLS enabled, no policies, denies all client access
- [ ] Storage: `chat_attachments` DELETE policy cannot orphan media referenced by live messages
- [ ] Storage: cleanup path exists on message/memory deletion (trigger or RPC)
- [ ] RPC functions: `SECURITY DEFINER`, safe `search_path`, internal authz checks present
- [ ] Role grants: no table-level grants to `anon`/`authenticated` bypassing RLS; no `service_role` in Flutter
- [ ] Realtime: publications enabled only for intended tables; delete broadcasts authorized
- [ ] Tests pass: success, unauthorized access, both connected users, offline/reconnect
