# Canonical Backend Schema — Together V2

## Migration Strategy

The canonical baseline migration for Together V2 is:

**`supabase/migrations/20261105160000_together_backend_baseline.sql`** (Kilo Code)

This migration is the single source of truth for the database schema. It is comprehensive, idempotent, and includes all tables, RLS policies, helper functions, RPCs, triggers, storage buckets, and realtime publication configuration.

## Canonical Migration Chain

| Order | File | Source | Description |
|-------|------|--------|-------------|
| 1 | `20261105160000_together_backend_baseline.sql` | Kilo Code | Complete baseline: all tables, RLS, functions, RPCs, triggers, storage, realtime |
| 2 | `20261106040000_security_patch_rls_hardening.sql` | Kilo Code | P0/P1/P2 RLS hardening: memories delete ownership, messages delete time window, notification read_at integrity |

## Tables (12 total)

| Table | Description | RLS | Policies |
|-------|-------------|-----|----------|
| `profiles` | User profiles | ✅ | SELECT self+partner, INSERT self, UPDATE self |
| `couples` | Couple entities | ✅ | SELECT active member only |
| `couple_members` | Membership (user_id PK) | ✅ | SELECT self+partner only, direct writes prohibited |
| `pair_invites` | Invitation codes | ✅ | SELECT/INSERT own, RPC-mediated |
| `pair_requests` | Pairing requests | ✅ | SELECT sender/receiver, RPC-mediated |
| `messages` | Chat messages | ✅ | SELECT active couple, INSERT as sender, DELETE own |
| `memories` | Photo memories | ✅ | SELECT active couple, INSERT as member, UPDATE favorite, DELETE as member (see SEC-01) |
| `shared_locations` | Location sharing | ✅ | SELECT active couple only, RPC-mediated writes |
| `shared_diary_entries` | Shared diary | ✅ | SELECT active couple, CRUD as author |
| `couple_presence` | Online/offline status | ✅ | SELECT active couple, RPC-mediated writes |
| `app_notifications` | In-app notifications | ✅ | SELECT recipient, UPDATE mark_read (see SEC-02) |
| `couple_disconnect_approvals` | Disconnect requests | ✅ | No client policies (denies all direct access) |

## Helper Functions (SECURITY DEFINER)

| Function | Purpose | Security |
|----------|---------|----------|
| `get_my_couple_id()` | Returns caller's active couple_id | SECURITY DEFINER, avoids RLS recursion |
| `get_my_partner_id()` | Returns caller's partner user_id | SECURITY DEFINER |
| `is_my_partner(p_user_id)` | Checks if user is caller's partner | SECURITY DEFINER |
| `is_active_couple_member(p_couple_id)` | Checks if caller is member of couple | SECURITY DEFINER |
| `set_updated_at()` | Auto-update timestamp trigger | No auth check (trigger context) |

## RPCs (SECURITY DEFINER)

| Function | Purpose | Auth Check | Concurrency Control |
|----------|---------|------------|-------------------|
| `create_pair_invite()` | Generate 6-char invite code | ✅ auth.uid() | pg_advisory_xact_lock |
| `request_pairing(p_code)` | Send pairing request | ✅ auth.uid() | pg_advisory_xact_lock + FOR UPDATE |
| `approve_pair_request(p_request_id)` | Accept pairing request | ✅ auth.uid() | FOR UPDATE + advisory locks |
| `reject_pair_request(p_request_id)` | Reject pairing request | ✅ auth.uid() | WHERE clause authorization |
| `list_pair_requests()` | List incoming requests | ✅ auth.uid() | WHERE receiver_id = auth.uid() |
| `mark_messages_as_read(p_couple_id)` | Mark messages read | ✅ auth.uid() + couple membership | WHERE clause |
| `start_my_location_sharing()` | Enable location sharing | ✅ auth.uid() + couple membership | WHERE clause |
| `update_my_location(lat, lng)` | Update GPS coordinates | ✅ auth.uid() + coordinate validation | WHERE clause |
| `stop_my_location_sharing()` | Disable location sharing | ✅ auth.uid() | WHERE user_id = auth.uid() |
| `get_pair_disconnect_status()` | Check disconnect status | ✅ auth.uid() | WHERE clause |
| `request_pair_disconnect()` | Request couple disconnect | ✅ auth.uid() | FOR UPDATE on couples |
| `cancel_pair_disconnect_request()` | Cancel own request | ✅ auth.uid() | WHERE clause |
| `decline_pair_disconnect_request()` | Decline partner's request | ✅ auth.uid() | WHERE clause |
| `finalize_pair_disconnect(p_couple_id)` | Finalize disconnect (service_role only) | ✅ auth.role() = 'service_role' | FOR UPDATE + 2-member check |
| `can_finalize_pair_disconnect(p_couple_id)` | Check if finalize allowed | ✅ auth.role() = 'service_role' | Read-only check |
| `enqueue_partner_notification(...)` | Create partner notification | ✅ SECURITY DEFINER | Trigger context |
| `update_my_presence()` | Update online status | ✅ auth.uid() + couple membership | ON CONFLICT upsert |
| `clear_my_presence()` | Clear online status | ✅ auth.uid() | WHERE user_id = auth.uid() |
| `set_message_important(p_message_id, p_is_important)` | Toggle message importance | ✅ auth.uid() + couple membership | WHERE clause |

## Triggers

| Trigger | Table | Timing | Function | Purpose |
|---------|-------|--------|----------|---------|
| `couple_members_enforce_two` | `couple_members` | BEFORE INSERT | `enforce_two_active_couple_members()` | Prevents 3+ members per couple (FOR UPDATE row locking) |
| `profiles_set_updated_at` | `profiles` | BEFORE INSERT/UPDATE | `set_updated_at()` | Auto timestamp |
| `couples_set_updated_at` | `couples` | BEFORE INSERT/UPDATE | `set_updated_at()` | Auto timestamp |
| `messages_notify_partner` | `messages` | AFTER INSERT | `notify_partner_of_message()` | Realtime notification |
| `shared_diary_entries_notify_partner` | `shared_diary_entries` | AFTER INSERT | `notify_partner_of_diary_entry()` | Realtime notification |
| `shared_diary_entries_set_updated_at` | `shared_diary_entries` | BEFORE UPDATE | `set_updated_at()` | Auto timestamp |

## Storage Buckets (3 total)

| Bucket | Public | Size Limit | MIME Types | Policies |
|--------|--------|------------|------------|----------|
| `avatars` | ❌ | 5 MiB | image/jpeg, image/jpg, image/png, image/webp | INSERT own path, SELECT self/partner, UPDATE own, DELETE own |
| `chat-attachments` | ❌ | 20 MiB | image/*, video/* | INSERT own path, SELECT couple, DELETE own path |
| `memories` | ❌ | 10 MiB | image/* | INSERT own path, SELECT couple, UPDATE own, DELETE couple |

All paths use `storage.foldername(name)` for first-segment validation and `cardinality() = 1` to prevent path traversal.

## Realtime Publication

Tables in `supabase_realtime`: messages, memories, shared_locations, shared_diary_entries, couple_presence, app_notifications

## Grants

- `REVOKE ALL` on all tables from PUBLIC, anon, authenticated
- Selective GRANTs per table (SELECT/INSERT/UPDATE/DELETE as appropriate)
- `REVOKE ALL` on all functions from PUBLIC, anon
- `GRANT EXECUTE` on RPCs to authenticated
- `GRANT EXECUTE` on `finalize_pair_disconnect` and `can_finalize_pair_disconnect` to service_role only
- `GRANT SELECT ON couples TO service_role`

## Rejected/Redundant Migrations

The following migrations were evaluated and rejected as redundant or conflicting:

| File | Source | Reason Rejected |
|------|--------|----------------|
| `20261104210000_baseline_pairing_profiles.sql` | Continue AI | Creates same baseline tables as canonical migration; would cause "already exists" conflicts. Security fixes already incorporated into canonical baseline. |
| `20261104220000_add_presence_and_last_seen.sql` | Continue AI | Uses `user_presence` table; canonical baseline uses `couple_presence` with equivalent `update_my_presence()`/`clear_my_presence()` RPCs. |
| `20261104220100_fix_couple_members_rls_recursion.sql` | Continue AI | Canonical baseline already has `enforce_two_active_couple_members()` trigger with `FOR UPDATE` row locking — equivalent or superior protection. |
| `20261104220700_storage_avatars_and_cleanup.sql` | Continue AI | Canonical baseline already creates avatars bucket with equivalent policies plus chat-attachments DELETE policy. |

## Security Findings Requiring Patch

| ID | Severity | Location | Issue | Fix |
|----|----------|----------|-------|-----|
| SEC-01 | P1 | `memories_delete_as_member` (line 445) | ANY couple member can delete ANY memory — no ownership check | Add `user_id = auth.uid()` to USING clause |
| SEC-02 | P1 | `messages_delete_own` (line 414) | Sender can hard-delete any own message even after partner read it | Add time window or require soft-delete (is_deleted) |
| SEC-03 | P2 | `app_notifications_mark_read` (line 501) | `WITH CHECK read_at IS NOT NULL` allows backdating/arbitrary timestamps | Change to `read_at = now()` |

## Migration Order Verification

The canonical migration must run first (timestamp `20261105160000`). The security patch migration must run second (timestamp `20261106040000`). All archived migrations in `supabase/migrations_archive/` are superseded and must not be applied.
