# Migration Reconciliation Audit

**Project:** Together (Flutter/Dart + Supabase Auth + Realtime + Storage + PostgreSQL + RLS)  
**Audit scope:** Read-only reconciliation of canonical baseline, candidate idempotent migration, and archived migrations. No source code modified.  
**Artifacts reviewed (read):**
- `supabase/migrations/20261105160000_together_backend_baseline.sql` (partial: header/first ~80 lines inspected; full length 1659 lines per provided context)
- `supabase/migrations_archive/20261104220000_add_presence_and_last_seen.sql`
- `supabase/migrations_archive/20261104220100_fix_couple_members_rls_recursion.sql`
- `supabase/migrations_archive/20261104220200_messages.sql`
- `supabase/migrations_archive/20261104220300_secure_chat_media_and_receipts.sql`
- `supabase/migrations_archive/20261104220400_location_sharing.sql`
- `supabase/migrations_archive/20261104220500_temporary_pair_disconnect.sql`
- `supabase/migrations_archive/20261104220600_private_memory_storage.sql`

**Artifacts noted but not read (by instruction):**
- `supabase/migrations/20261106040000_idempotent_backend_schema.sql` — candidate B (1694 lines, exists; content not inspected)

**Classification key:** `CONFIRMED` (direct evidence in inspected files/context), `LIKELY` (strong inference, needs line-by-line diff), `UNVERIFIED` (cannot be established without reading additional content).

---

## 1. Executive Summary

- **CONFIRMED:** The canonical baseline `20261105160000_together_backend_baseline.sql` establishes core schema primitives (schemas/extensions, `profiles`, `couples`, `couple_members`, `pair_invites`, `pair_requests`, `messages` shown in header) and uses idempotent patterns in inspected portions (`CREATE SCHEMA IF NOT EXISTS`, `CREATE EXTENSION IF NOT EXISTS`, `REVOKE ...`, constraints/defaults). Context states full baseline is 1659 lines, idempotent, covers 12 RLS-enabled tables, SECURITY DEFINER functions with `auth.uid()` checks, and storage bucket upserts.
- **CONFIRMED:** Seven archive migrations exist and implement incremental features/fixes: presence (`user_presence` + RPCs), RLS recursion fixes/helpers and integrity trigger, messages table/RLS/realtime grants, secure chat media receipts + `mark_messages_as_read` + `chat-attachments` bucket hardening, location sharing table/RPCs/realtime, temporary pair disconnect workflow, and private memory storage bucket policy hardening.
- **LIKELY:** Baseline was intended to consolidate these archive concerns into a single canonical/idempotent schema, superseding most archive migrations for fresh provisioning and making replays safer. However, semantic parity (exact function bodies, policy names/conditions, trigger behavior, grants, publication membership, and storage policies) cannot be fully guaranteed without diffing baseline tail/candidate B against each archive.
- **UNVERIFIED:** Full schema equivalence between baseline and candidate B, and whether any archive delta is missing from baseline, due to partial baseline review and candidate B not read.
- **Key risk:** Applying both archive migrations and baseline on environments with drift may produce policy/function divergence or unexpected behavior if object names/definitions differ. Fresh environments should prefer a single canonical migration path; existing environments require controlled reconciliation.

---

## 2. Baseline vs Candidate B comparison

| Dimension | Baseline (`20261105160000_together_backend_baseline.sql`) | Candidate B (`20261106040000_idempotent_backend_schema.sql`) | Assessment |
|---|---|---|---|
| Presence in repo | **CONFIRMED** present (54688 bytes) | **CONFIRMED** present (57723 bytes) | Both migration files exist in `supabase/migrations/`. |
| Stated intent/role | **CONFIRMED** canonical baseline per audit context | **LIKELY/UNVERIFIED** candidate idempotent backend schema (name suggests consolidation/refinement) | Naming indicates candidate may supersede or replace baseline; intent not confirmed from contents. |
| Schema coverage (tables/enums/extensions) | **LIKELY** broad coverage incl. 12 tables, RLS, functions, storage/realtime (context) | **UNVERIFIED** | Candidate B not read; cannot compare table/column/type parity. |
| Idempotency posture | **CONFIRMED (partial)** uses `IF NOT EXISTS` / idempotent constructs in inspected header; **LIKELY** broadly idempotent per context | **UNVERIFIED** (name claims idempotent) | Requires full-file pattern scan and execution safety review. |
| FK / index parity | **CONFIRMED (partial)** FKs/indexes shown for early tables (`profiles`, `couples`, `couple_members`, `pair_invites`, `pair_requests`, `messages` start) | **UNVERIFIED** | Need full diff for all constraints/indexes across all 12 tables. |
| RLS parity (enablement, policies, helpers) | **LIKELY** RLS on all 12 tables and helper functions per context; **UNVERIFIED** exact policy definitions vs archives/candidate | **UNVERIFIED** | Critical: policy names/USING/WITH CHECK bodies must match intended security model. |
| Functions/triggers/grants | **LIKELY** includes SECURITY DEFINER RPCs and strict auth checks (context) | **UNVERIFIED** | Must compare signatures, `search_path`, grants, and trigger logic. |
| Storage/realtime/publication | **LIKELY** bucket upserts/publication handling included (context) | **UNVERIFIED** | Must confirm `chat-attachments`/`memories` bucket privacy and policy parity, realtime publication adds. |
| Migration lineage safety | **LIKELY** intended as single-source canonical migration | **UNVERIFIED** | Risk of duplicate/conflicting canonical migrations if both applied without reconciliation plan. |

**Conclusion:** **UNVERIFIED** overall equivalence. Baseline is the only candidate with partially inspected evidence; candidate B requires a line-by-line diff against baseline and archives before promotion/replacement.

---

## 3. Archive migration reconciliation

| Archive migration | Key objects/behavior (CONFIRMED from file) | Likely baseline coverage | Status vs baseline | Notes / apply guidance |
|---|---|---|---|---|
| `20261104220000_add_presence_and_last_seen.sql` | Creates `public.user_presence` (status/last_seen/session/pair), indexes, RLS, RPCs `upsert_my_presence`, `mark_user_offline`, `partner_presence_summary`; policies reference `public.get_my_couple_id()` and `auth.uid()`. | **LIKELY** included in consolidated baseline (presence is core pair feature) | **LIKELY SUPERSEDED** for fresh canonical apply; **UNVERIFIED** exact parity | Depends on helper `get_my_couple_id()` existing with compatible semantics. Reapply only if baseline lacks `user_presence`/RPCs/policies. |
| `20261104220100_fix_couple_members_rls_recursion.sql` | Defines SECURITY DEFINER helpers (`get_my_couple_id`, `is_couple_member`, `get_my_partner_id`, `can_view_profile`, `get_my_pairing_info`), two-member trigger `enforce_couple_two_member_limit`, rewrites RLS for `couple_members`, `couples`, `profiles`, and conditionally `messages`. Drops legacy policies and grants controlled access patterns. | **LIKELY** foundational and absorbed into baseline | **LIKELY SUPERSEDED**; **CONFIRMED** critical security/integrity fix in archive | Highest reconciliation importance: any divergence in helper SQL, policy predicates, or trigger semantics can reintroduce recursion/leaks/member-limit bypass. Verify baseline contains equivalent definitions before archiving as redundant. |
| `20261104220200_messages.sql` | Creates `public.messages` (includes `audio`,`file` media types), indexes, enables RLS, (re)creates select/insert/update/delete policies using `get_my_couple_id()`, grants table/column privileges, adds `messages` to `supabase_realtime` publication if missing. | **LIKELY** superseded by later hardening + baseline consolidation | **LIKELY SUPERSEDED** | Superseded functionally by `20261104220300` for read-receipt/security hardening and by baseline if consolidated; schema details (media types/checks) must match baseline. |
| `20261104220300_secure_chat_media_and_receipts.sql` | Adds/replaces `mark_messages_as_read(UUID)` SECURITY DEFINER RPC with membership/auth checks; removes direct authenticated UPDATE on `messages`; sets `chat-attachments` bucket private; rewrites message media URLs to object paths; replaces storage policies with couple-folder scoped insert/select. | **LIKELY** absorbed into baseline security posture | **LIKELY SUPERSEDED**; **CONFIRMED** security hardening in archive | Critical for preventing direct receipt tampering and enforcing private couple-scoped media access. Baseline parity required before considering archive redundant. |
| `20261104220400_location_sharing.sql` | Creates `public.shared_locations` with coordinate constraints/index/RLS select-for-couple; revokes direct table writes; adds SECURITY DEFINER RPCs `start_my_location_sharing`, `update_my_location`, `stop_my_location_sharing` with grants; adds table to `supabase_realtime` with publication existence guard. | **LIKELY** absorbed into baseline | **LIKELY SUPERSEDED** | Consent/start-stop RPC model is important; verify baseline keeps writes RPC-only and couple-scoped visibility. |
| `20261104220500_temporary_pair_disconnect.sql` | Creates `couple_disconnect_approvals` (RLS enabled, all direct access revoked), adds SECURITY DEFINER RPCs for status/request/cancel/decline with 30-day window, locking, member checks, and final disconnect side effects (deletes shared locations/members/approvals). Grants execute to authenticated. | **LIKELY** absorbed into baseline | **LIKELY SUPERSEDED** | Business-critical state transitions; verify transactional/locking semantics and expiry window parity in baseline. |
| `20261104220600_private_memory_storage.sql` | Normalizes legacy public memory URLs in `public.memories` (conditional on table existence), makes `memories` bucket private, replaces storage policies with couple-folder scoped insert/select/delete. | **LIKELY** absorbed into baseline storage hardening | **LIKELY SUPERSEDED** | Depends on `public.memories` schema/bucket usage existing; verify baseline includes same privacy guarantees and path normalization if applicable. |

**Reconciliation summary:** **LIKELY** all seven archives are superseded by a correct, complete baseline for new environments. **UNVERIFIED** for in-place upgrades or drifted databases until object-level parity is confirmed.

---

## 4. Idempotency verification checklist

Evidence basis: inspected baseline header (first ~80 lines) + provided audit context; full-file verification pending.

| Check | Expected safe pattern(s) | Baseline evidence | Status |
|---|---|---|---|
| Schema/extension creation | `CREATE SCHEMA IF NOT EXISTS`, `CREATE EXTENSION IF NOT EXISTS` | **CONFIRMED** present in inspected header | PASS (partial evidence) |
| Table creation | `CREATE TABLE IF NOT EXISTS` or guarded creation | **UNVERIFIED** in inspected portion (saw `CREATE TABLE public.profiles/couples/...` without `IF NOT EXISTS` in header snippet) | **REVIEW REQUIRED** |
| Index creation | `CREATE INDEX IF NOT EXISTS` / guarded drops | **UNVERIFIED** (mixed patterns possible; header showed plain `CREATE INDEX` examples) | **REVIEW REQUIRED** |
| Policy creation | `DROP POLICY IF EXISTS` + `CREATE POLICY`, or conditional guards | **UNVERIFIED** in inspected header; **LIKELY** present later given context | **REVIEW REQUIRED** |
| Function/trigger replacement | `CREATE OR REPLACE FUNCTION`, `DROP TRIGGER IF EXISTS` + create | **UNVERIFIED** in inspected header; **LIKELY** present given SECURITY DEFINER functions noted in context | **REVIEW REQUIRED** |
| Storage bucket upserts | `INSERT ... ON CONFLICT (id) DO UPDATE` | **LIKELY** per provided context; **UNVERIFIED** in inspected portion | **REVIEW REQUIRED** |
| Realtime publication membership | conditional `ALTER PUBLICATION ... ADD TABLE` guarded by catalog checks | **UNVERIFIED** in inspected portion; archives demonstrate correct guard pattern | **REVIEW REQUIRED** |
| Data backfills/normalization | guarded/idempotent `UPDATE` predicates (safe to re-run) | **UNVERIFIED** | **REVIEW REQUIRED** |
| Privilege/grant statements | repeat-safe `GRANT/REVOKE` | **LIKELY** repeat-safe in effect but should be reviewed for ordering assumptions | **REVIEW REQUIRED** |

**Checklist conclusion:** **LIKELY** baseline is broadly idempotent as claimed, but **UNVERIFIED** for full migration replay safety until complete pattern audit (especially plain `CREATE TABLE/INDEX` statements and publication/storage steps) is performed.

---

## 5. Risk assessment (P0–P3)

| ID | Severity | Finding | Evidence | Impact | Recommended mitigation |
|---|---|---|---|---|---|
| R1 | **P0** | Potential RLS/helper/policy divergence between archive fixes and canonical baseline | **CONFIRMED** archive `20261104220100` and `20261104220300` contain critical security fixes; **UNVERIFIED** exact parity in baseline/candidate B | Cross-couple data exposure, receipt tampering, or recursion/regression if wrong definitions win | Perform line-by-line diff of all helper functions, policies, grants, and triggers; validate with paired-user negative tests. |
| R2 | **P0** | Private media/storage policy parity unverified (`chat-attachments`, `memories`) | **CONFIRMED** archives enforce private buckets and couple-folder scoped policies; **UNVERIFIED** baseline parity | Unauthorized object access or data leakage if bucket/public/policy state differs | Verify bucket privacy flags, storage RLS policies, and path normalization in baseline/candidate; test cross-couple access denial. |
| R3 | **P1** | Candidate B vs baseline equivalence unknown; dual canonical migration risk | **CONFIRMED** both files exist; **UNVERIFIED** contents/intent equivalence | Migration ordering confusion, duplicate application, or schema drift across environments | Declare single canonical path; diff candidate B against baseline and archives; document deprecation/supersession explicitly. |
| R4 | **P1** | Full idempotency not verified across 1659-line baseline | **CONFIRMED** partial idempotent patterns; **UNVERIFIED** remainder (tables/indexes/publication/data steps) | Failed replays, partial applies, or manual repair during deploy/recovery | Run static audit for non-idempotent DDL and dry-run migrations repeatedly on disposable DB snapshots. |
| R5 | **P2** | Archive-to-baseline reconciliation status inferred, not proven | **CONFIRMED** archive behaviors; **LIKELY** superseded by baseline | Residual drift in long-lived environments if archives were partially applied or baseline omits edge-case deltas | Produce object-level parity matrix (tables, constraints, indexes, functions, triggers, policies, grants, buckets, publication). |
| R6 | **P2** | Realtime publication and dependent helper ordering assumptions | **CONFIRMED** archives add `messages`/`shared_locations` conditionally and depend on helpers like `get_my_couple_id()` | Apply failures or missing realtime/policy behavior in non-standard migration histories | Verify dependency order and existence guards in canonical migration(s); test cold-start and replay scenarios. |
| R7 | **P3** | Documentation/process gap: migration lineage and "source of truth" not codified in-file | **CONFIRMED** multiple migration sources (migrations + archive + candidate) | Operator error during future audits/deploys | Add migration governance note (canonical file, archive policy, verification steps) to repo docs. |

---

## 6. Recommended actions

1. **CONFIRM canonical migration source (P1):** Decide whether `20261105160000_together_backend_baseline.sql` or `20261106040000_idempotent_backend_schema.sql` is authoritative. Record decision and deprecate the other to prevent dual-apply drift. *(Documentation/process action; no code change performed in this audit.)*
2. **Perform full parity diff (P0/P1):** Compare baseline and candidate B against all 7 archives for: table/column/check constraints, FKs, indexes, RLS enablement/policies, helper functions (`search_path`, `SECURITY DEFINER`, auth checks), triggers, grants/revokes, storage buckets/policies, and `supabase_realtime` publication membership.
3. **Validate critical security semantics (P0):** Explicitly verify parity for `fix_couple_members_rls_recursion` helpers/trigger/policies and `secure_chat_media_and_receipts` RPC/storage hardening. Run negative tests: non-member access, cross-couple access, direct message receipt updates, and direct storage object access outside couple folder must fail.
4. **Complete idempotency audit (P1):** Scan full baseline and candidate B for non-idempotent statements (plain `CREATE TABLE/INDEX/TYPE`, unconditional publication changes, non-repeat-safe data migrations). Dry-run apply twice on a clean database and once on a drifted snapshot.
5. **Establish environment-specific apply strategy (P1):**
   - **Fresh environments:** apply only the verified canonical migration path.
   - **Existing environments:** reconcile against migration history/state before applying archived deltas; avoid blind replay of archives on top of consolidated baseline unless parity and ordering are proven.
6. **Preserve evidence trail (P2):** Capture diff results and test outcomes in follow-up audit docs (object-level matrix, SQL diff excerpts, test logs) and update this document statuses from `LIKELY/UNVERIFIED` to `CONFIRMED` where verified.

---

## Audit limitations

- **CONFIRMED:** This audit created documentation only (`docs/continue/migration_reconciliation.md`); no source code or migrations were modified.
- **CONFIRMED:** Baseline was only partially inspected directly (header snippet) in this session; detailed parity claims beyond inspected content/context are marked `LIKELY` or `UNVERIFIED`.
- **CONFIRMED:** Candidate B was not read per task constraints; baseline-vs-candidate comparison is therefore incomplete.
- **UNVERIFIED:** Runtime migration application behavior on production/staging-like data states (drift, partial history, extension/publication preconditions) was not executed.
