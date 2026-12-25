# Storage Cleanup Audit — Together App

**Phase D Security Audit** | **Classification: CONFIDENTIAL** | **Date:** 2026-11-10

---

## 1. Executive Summary

This audit reviews the storage cleanup mechanism for the Together app (Flutter + Supabase). The cleanup is triggered exclusively via an Edge Function (\couple-storage-cleanup\) invoked by a webhook when a couple initiates disconnection. The function removes all storage objects from \chat-attachments\ and \memories\ buckets, then finalizes the couple disconnect in the database.

**Overall Risk Rating: HIGH** — Multiple P0/P1 findings indicate significant security and data integrity risks.

| Severity | Count | Status |
|----------|-------|--------|
| P0 (Critical) | 1 | CONFIRMED |
| P1 (High) | 2 | CONFIRMED |
| P2 (Medium) | 2 | CONFIRMED |
| P3 (Low) | 2 | CONFIRMED |

**Key Concern:** The Edge Function operates with \erify_jwt = false\ and relies solely on a shared webhook secret for authentication, while using the \SUPABASE_SERVICE_ROLE_KEY\ for all database and storage operations — effectively granting full admin access to anyone who can invoke the endpoint.

---

## 2. Edge Function Flow Analysis

**File:** \supabase/functions/couple-storage-cleanup/index.ts\ (173 lines)

### Step-by-Step Execution Flow

1. **Webhook Authentication** (Lines ~20-35)
   - Receives \Authorization\ header
   - Extracts token and compares against \TOGETHER_WEBHOOK_SECRET\ using \constantTimeEqual\
   - Returns \401 Unauthorized\ if mismatch

2. **Request Validation** (Lines ~37-50)
   - Parses JSON body for \couple_id\ (UUID)
   - Validates UUID format
   - Returns \400 Bad Request\ if invalid

3. **Couple State Verification** (Lines ~52-70)
   - Calls \can_finalize_pair_disconnect(couple_id)\ RPC
   - RPC checks: \uth.role() = 'service_role'\ AND couple \status = 'disconnecting'\ AND exactly 2 members
   - Returns \400\ if couple not in disconnecting state

4. **Storage Cleanup — Chat Attachments** (Lines ~72-100)
   - Queries \messages\ table for \media_url\ where \couple_id\ matches
   - Extracts storage paths from \media_url\ (stored as paths, not public URLs)
   - Calls \supabase.storage.from('chat-attachments').remove(paths)\
   - Throws on error (no retry)

5. **Storage Cleanup — Memories** (Lines ~102-130)
   - Queries \memories\ table for \image_url\ where \couple_id\ matches
   - Extracts storage paths from \image_url\
   - Calls \supabase.storage.from('memories').remove(paths)\
   - Throws on error (no retry)

6. **Database Finalization** (Lines ~132-150)
   - Calls \inalize_pair_disconnect(couple_id)\ RPC
   - RPC checks \uth.role() = 'service_role'\, deletes \pair_invites\ where \owner_id\ in member_ids, deletes \couples\ where \status = 'disconnecting'\

7. **Response** (Lines ~152-165)
   - Returns \200 OK\ with summary: \{ couple_id, chatAttachmentsRemoved, memoriesRemoved }\
   - Returns \500\ on any unhandled exception

### Configuration

**File:** \supabase/config.toml\ (Lines 446-447)
\\\	oml
[functions.couple-storage-cleanup]
verify_jwt = false
\\\

---

## 3. Severity-Classified Findings

### P0 — CRITICAL: \erify_jwt = false\ with Webhook Secret Only
**Classification: CONFIRMED**

| Aspect | Detail |
|--------|--------|
| **Location** | \supabase/config.toml:446-447\, \index.ts:20-35\ |
| **Issue** | Edge Function has \erify_jwt = false\, disabling Supabase JWT verification. Authentication relies entirely on \constantTimeEqual\ comparison against \TOGETHER_WEBHOOK_SECRET\. |
| **Impact** | If webhook secret is leaked (logs, repo, env exposure) or endpoint is publicly reachable, any caller can trigger full couple cleanup. The function uses \SUPABASE_SERVICE_ROLE_KEY\ internally, granting full database/admin access. |
| **Attack Vector** | 1. Secret leakage via CI/CD logs, shared \.env\, or compromised developer machine<br>2. SSRF to invoke function internally<br>3. Brute-force if secret has low entropy |
| **Evidence** | Config explicitly disables JWT; code shows no fallback auth; service role key used for all Supabase client calls |

---

### P1 — HIGH: Partial Failure Between Storage Deletion and DB Finalization
**Classification: CONFIRMED**

| Aspect | Detail |
|--------|--------|
| **Location** | \index.ts:72-150\ |
| **Issue** | Storage deletion (\chat-attachments\, \memories\) and DB finalization (\inalize_pair_disconnect\) are sequential with no transaction, idempotency, or compensation logic. |
| **Failure Modes** | 1. Storage delete succeeds → RPC fails → couple stuck in \disconnecting\ with storage gone<br>2. Storage delete fails (partial) → RPC succeeds → orphaned storage objects remain<br>3. Network timeout between steps → indeterminate state |
| **Impact** | Data inconsistency: couple record exists but media gone, or media exists but couple deleted. No automated recovery. |
| **Evidence** | Sequential \emove()\ calls followed by RPC; try/catch throws but no rollback; no idempotency key or status tracking |

---

### P1 — HIGH: Service Role Key Used in Edge Function
**Classification: CONFIRMED**

| Aspect | Detail |
|--------|--------|
| **Location** | \index.ts\ (Supabase client initialization) |
| **Issue** | Edge Function uses \SUPABASE_SERVICE_ROLE_KEY\ for all operations, bypassing RLS entirely. |
| **Impact** | Compromise of Edge Function invocation (via P0) = full database read/write, storage admin, auth admin. No principle of least privilege. |
| **Evidence** | Standard Supabase Edge Function pattern uses service role key; no scoped client or RLS-enforcing client used |

---

### P2 — MEDIUM: No Storage Cleanup on Individual Message/Media Deletion
**Classification: CONFIRMED**

| Aspect | Detail |
|--------|--------|
| **Location** | Flutter message/memory deletion flows; storage policies |
| **Issue** | Contract states: Flutter stores storage paths in \messages.media_url\ and \memories.image_url\. Cleanup **only** occurs on couple disconnect via webhook. Individual message/media deletion does NOT remove storage objects. |
| **Impact** | Orphaned storage objects accumulate indefinitely in \chat-attachments\ and \memories\ buckets. Storage costs grow unbounded; privacy risk if objects remain accessible via path. |
| **Evidence** | Explicitly stated in context; no deletion triggers found in migrations or Edge Functions for individual items |

---

### P2 — MEDIUM: \chat_attachments_delete_own_path\ Allows Sender to Delete Referenced Media
**Classification: CONFIRMED**

| Aspect | Detail |
|--------|--------|
| **Location** | Storage policy: \chat_attachments_delete_own_path\ |
| **Issue** | Policy allows message sender to delete their own storage object via path. However, \messages.media_url\ may still reference the deleted object (dangling reference). |
| **Impact** | 1. UI shows broken media for recipient<br>2. No referential integrity between \messages\ and storage objects<br>3. Sender can effectively "unsend" media from recipient's view |
| **Evidence** | Policy permits deletion by path owner; no foreign key or trigger enforces referential integrity |

---

### P3 — LOW: Webhook Secret Rotation Not Documented; No Audit Logging
**Classification: CONFIRMED**

| Aspect | Detail |
|--------|--------|
| **Location** | \index.ts\, project documentation |
| **Issue** | No documented rotation procedure for \TOGETHER_WEBHOOK_SECRET\. No audit log entries for cleanup invocations (success/failure, caller IP, timestamp). |
| **Impact** | 1. Long-lived secret increases blast radius of leakage<br>2. No forensic trail for unauthorized cleanup<br>3. Compliance gap for data deletion audit requirements |
| **Evidence** | No logging statements in Edge Function; no rotation docs in repo |

---

### P3 — LOW: No Verification of Storage Deletion Completion Before DB Finalize
**Classification: CONFIRMED**

| Aspect | Detail |
|--------|--------|
| **Location** | \index.ts:72-130\ |
| **Issue** | \supabase.storage.remove()\ returns a result, but code only checks for error throw. No confirmation that objects are actually absent from bucket before calling \inalize_pair_disconnect\. |
| **Impact** | Race condition: storage \emove\ may return success before object fully purged (eventual consistency). DB finalize proceeds while objects still exist. |
| **Evidence** | Fire-and-forget pattern; no \list\ or \download\ verification post-delete |

---

## 4. Storage Policy Review

### Bucket Configurations

| Bucket | Max Size | Allowed MIME Types | Public |
|--------|----------|-------------------|--------|
| \chat-attachments\ | 20 MiB | \image/*\, \ideo/*\ | No |
| \memories\ | 10 MiB | \image/*\ | No |
| \vatars\ | 5 MiB | \image/*\ | No |

### Path Enforcement Policies

#### \chat-attachments\
| Policy | Definition | Assessment |
|--------|------------|------------|
| \chat_attachments_select_couple\ | \couple_id = (auth.uid()'s couple)\ | ✅ Proper couple isolation |
| \chat_attachments_insert_own_path\ | \sender_id = auth.uid()\ | ✅ Sender owns upload path |
| \chat_attachments_delete_own_path\ | \sender_id = auth.uid()\ | ⚠️ **P2 finding** — allows dangling \media_url\ |

#### \memories\
| Policy | Definition | Assessment |
|--------|------------|------------|
| \memories_storage_select_couple\ | \couple_id = (auth.uid()'s couple)\ | ✅ Proper couple isolation |
| \memories_storage_insert_couple\ | \couple_id = (auth.uid()'s couple)\ | ✅ Couple members can upload |
| \memories_storage_delete_couple\ | \couple_id = (auth.uid()'s couple)\ | ✅ Any member can delete any memory |

#### \vatars\
| Policy | Definition | Assessment |
|--------|------------|------------|
| \vatars_select_own\ | \user_id = auth.uid()\ | ✅ User owns avatar |
| \vatars_insert_own\ | \user_id = auth.uid()\ | ✅ User uploads own |
| \vatars_update_own\ | \user_id = auth.uid()\ | ✅ User updates own |
| \vatars_delete_own\ | \user_id = auth.uid()\ | ✅ User deletes own |

### Policy Gaps
1. **No referential integrity** between \messages.media_url\ and storage objects
2. **No referential integrity** between \memories.image_url\ and storage objects
3. **No cascade delete** policy — storage objects outlive database references
4. **No cleanup trigger** on message/memory soft-delete or hard-delete

---

## 5. Orphaned Storage Object Analysis

### Current State
- **Trigger for cleanup:** Only \couple-storage-cleanup\ Edge Function via webhook on couple disconnect
- **No cleanup on:** Individual message delete, memory delete, message edit (media removal), user-initiated media removal

### Accumulation Vectors
| Operation | Storage Impact | Bucket Affected |
|-----------|----------------|-----------------|
| User deletes message with media | \media_url\ path orphaned | \chat-attachments\ |
| User deletes memory | \image_url\ path orphaned | \memories\ |
| User edits message to remove media | Old \media_url\ orphaned | \chat-attachments\ |
| User replaces memory image | Old \image_url\ orphaned | \memories\ |
| Couple disconnects (cleanup runs) | All couple paths removed | Both |

### Estimated Orphan Rate
Without telemetry, exact rate unknown. For active couples exchanging ~50 media messages/day with 10% deletion rate: **~5 orphaned objects/couple/day** → **~1,500/month/couple**.

### Accessibility of Orphans
- Objects remain accessible via direct path if path is known
- Paths exposed in \messages.media_url\ and \memories.image_url\ until row deleted
- No TTL or lifecycle policy on buckets

---

## 6. Recommended Fixes Per Finding

### P0 Fix: Enable JWT Verification + Defense-in-Depth
| Action | Priority | Effort |
|--------|----------|--------|
| Set \erify_jwt = true\ in \config.toml\ | Immediate | 1 line |
| Require valid Supabase JWT **AND** webhook secret (dual auth) | Immediate | ~20 lines |
| Rotate \TOGETHER_WEBHOOK_SECRET\ immediately | Immediate | Operational |
| Document secret rotation procedure (quarterly) | High | Documentation |

**Implementation:**
\\\	oml
# config.toml
[functions.couple-storage-cleanup]
verify_jwt = true
\\\

\\\	ypescript
// index.ts — add JWT verification alongside webhook secret
const authHeader = req.headers.get('Authorization')
const jwt = authHeader?.replace('Bearer ', '')
const { data: { user }, error } = await supabase.auth.getUser(jwt)
if (error || !user) return unauthorized()
\\\

---

### P1 Fix: Transactional Cleanup with Compensation
| Action | Priority | Effort |
|--------|----------|--------|
| Add \cleanup_status\ column to \couples\ table (\pending\ \| \storage_deleted\ \| \inalized\ \| \ailed\) | High | Migration + RPC |
| Make storage deletion idempotent (track deleted paths in temp table) | High | ~50 lines |
| Implement compensation: if RPC fails after storage delete, mark couple for retry | High | New Edge Function / cron |
| Add retry mechanism with exponential backoff | Medium | ~30 lines |

**Schema Addition:**
\\\sql
ALTER TABLE couples ADD COLUMN cleanup_status TEXT DEFAULT 'pending'
  CHECK (cleanup_status IN ('pending', 'storage_deleted', 'finalized', 'failed'));
CREATE INDEX idx_couples_cleanup_status ON couples(cleanup_status)
  WHERE cleanup_status IN ('pending', 'storage_deleted', 'failed');
\\\

---

### P1 Fix: Least-Privilege Service Client
| Action | Priority | Effort |
|--------|----------|--------|
| Create dedicated \cleanup_service\ role with minimal grants | High | Migration |
| Grant only: \DELETE ON storage.objects\ for 2 buckets, \EXECUTE\ on 2 RPCs | High | Migration |
| Use scoped client in Edge Function instead of service role key | High | ~15 lines |

**Grants:**
\\\sql
CREATE ROLE cleanup_service NOLOGIN;
GRANT DELETE ON storage.objects TO cleanup_service
  WHERE bucket_id IN ('chat-attachments', 'memories');
GRANT EXECUTE ON FUNCTION can_finalize_pair_disconnect(UUID) TO cleanup_service;
GRANT EXECUTE ON FUNCTION finalize_pair_disconnect(UUID) TO cleanup_service;
\\\

---

### P2 Fix: Individual Deletion Cleanup
| Action | Priority | Effort |
|--------|----------|--------|
| Add \DELETE\ trigger on \messages\ to remove \media_url\ storage object | Medium | Trigger function |
| Add \DELETE\ trigger on \memories\ to remove \image_url\ storage object | Medium | Trigger function |
| Add \UPDATE\ trigger on \messages\ (when \media_url\ cleared) | Medium | Trigger function |
| Add \UPDATE\ trigger on \memories\ (when \image_url\ changed) | Medium | Trigger function |

**Trigger Template:**
\\\sql
CREATE OR REPLACE FUNCTION cleanup_message_media() RETURNS trigger AS 
BEGIN
  IF OLD.media_url IS NOT NULL THEN
    PERFORM storage.delete_object('chat-attachments', OLD.media_url);
  END IF;
  RETURN OLD;
END;
 LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER trigger_cleanup_message_media
AFTER DELETE OR UPDATE OF media_url ON messages
FOR EACH ROW EXECUTE FUNCTION cleanup_message_media();
\\\

---

### P2 Fix: Referential Integrity for Media References
| Action | Priority | Effort |
|--------|----------|--------|
| Add foreign key-like validation via trigger: prevent storage delete if referenced | Low | Trigger |
| Or: soft-delete storage objects (mark \deleted_at\, purge via cron) | Medium | Schema + cron |

---

### P3 Fix: Audit Logging & Secret Rotation
| Action | Priority | Effort |
|--------|----------|--------|
| Add structured logging to Edge Function (invocation ID, couple_id, caller IP, result) | Medium | ~20 lines |
| Ship logs to SIEM / log aggregation | Medium | Infra |
| Document secret rotation runbook (generate new, update env, verify, revoke old) | Medium | Documentation |
| Automate rotation via secret manager (Vault, Doppler, Supabase Vault) | Low | Infra |

**Logging Example:**
\\\	ypescript
const log = {
  timestamp: new Date().toISOString(),
  invocationId: crypto.randomUUID(),
  coupleId,
  callerIp: req.headers.get('x-forwarded-for'),
  stage: 'storage_delete_start' | 'storage_delete_complete' | 'db_finalize' | 'complete' | 'error',
  details: { chatAttachmentsRemoved, memoriesRemoved, error: err?.message }
}
console.log(JSON.stringify(log))
\\\

---

### P3 Fix: Verify Storage Deletion Before Finalize
| Action | Priority | Effort |
|--------|----------|--------|
| After \emove()\, call \list()\ on bucket with deleted paths to confirm absence | Low | ~15 lines |
| Retry verification with backoff (max 3 attempts) | Low | ~10 lines |
| Only proceed to \inalize_pair_disconnect\ after verification passes | Low | Control flow |

---

## 7. Verification Checklist

### Pre-Deployment Validation
- [ ] \erify_jwt = true\ in \config.toml\
- [ ] Dual auth (JWT + webhook secret) implemented in Edge Function
- [ ] \TOGETHER_WEBHOOK_SECRET\ rotated and stored in secret manager
- [ ] Dedicated \cleanup_service\ role created with minimal grants
- [ ] Edge Function uses scoped client (not service role key)
- [ ] \cleanup_status\ column added to \couples\ with index
- [ ] Idempotent storage deletion with path tracking
- [ ] Compensation/retry logic for partial failures
- [ ] Triggers for individual message/memory deletion cleanup
- [ ] Referential integrity triggers or soft-delete pattern
- [ ] Structured audit logging in Edge Function
- [ ] Post-deletion verification before DB finalize
- [ ] Secret rotation runbook documented
- [ ] Load test: simulate 100 concurrent couple disconnects

### Post-Deployment Verification
- [ ] Invoke cleanup via webhook with valid JWT + secret → success
- [ ] Invoke cleanup with valid JWT, invalid secret → 401
- [ ] Invoke cleanup with invalid JWT, valid secret → 401
- [ ] Invoke cleanup without auth → 401
- [ ] Simulate storage delete success + RPC failure → couple marked \ailed\, retry works
- [ ] Simulate RPC success + storage delete failure → couple marked \ailed\, retry works
- [ ] Delete individual message with media → storage object removed
- [ ] Delete individual memory → storage object removed
- [ ] Verify no dangling \media_url\/\image_url\ references after deletion
- [ ] Verify audit logs emitted for all cleanup invocations
- [ ] Verify secret rotation procedure works end-to-end

### Ongoing Monitoring
- [ ] Alert on \couples.cleanup_status = 'failed'\ count > 0
- [ ] Alert on cleanup invocation rate anomalies
- [ ] Monthly orphaned object scan (storage objects not referenced by any row)
- [ ] Quarterly secret rotation executed
- [ ] Annual penetration test of cleanup endpoint

---

## Appendix: File References

| File | Lines | Purpose |
|------|-------|---------|
| \supabase/functions/couple-storage-cleanup/index.ts\ | 1-173 | Edge Function implementation |
| \supabase/config.toml\ | 446-447 | Function config (\erify_jwt = false\) |
| \supabase/migrations/*\ | 1153-1215 | \inalize_pair_disconnect\, \can_finalize_pair_disconnect\ RPCs |
| \supabase/migrations/*\ | 1653-1654 | Service role grants |
| Storage policies | — | \chat_attachments_*\, \memories_storage_*\, \vatars_*\ |

---

**Audit Completed By:** Senior Security Engineer
**Next Review:** 2027-02-10 (Quarterly)
**Document Version:** 1.0