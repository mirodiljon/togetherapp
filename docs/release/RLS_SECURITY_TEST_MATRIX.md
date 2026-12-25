# RLS Security Test Matrix — Together V2 Phase 7

## Test Identities

| Identity | Role | Relationship |
|----------|------|--------------|
| User A | Authenticated | Member of Couple 1 (with User B) |
| User B | Authenticated | Member of Couple 1 (with User A) |
| User C | Authenticated | Unrelated (no couple) |
| Unauthenticated | anon | No authentication |

## RLS Policy Test Matrix

### profiles table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-P-01 | SELECT own profile | User A | ALLOWED | BLOCKED |
| RLS-P-02 | SELECT partner profile | User A | ALLOWED (is_my_partner) | BLOCKED |
| RLS-P-03 | SELECT unrelated user profile | User C | DENIED | BLOCKED |
| RLS-P-04 | INSERT own profile | User A | ALLOWED | BLOCKED |
| RLS-P-05 | UPDATE own profile | User A | ALLOWED | BLOCKED |
| RLS-P-06 | UPDATE partner profile | User A | DENIED | BLOCKED |

### couples table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-C-01 | SELECT active couple | User A | ALLOWED (get_my_couple_id) | BLOCKED |
| RLS-C-02 | SELECT unrelated couple | User C | DENIED | BLOCKED |
| RLS-C-03 | INSERT couple | User A | DENIED (RPC-only) | BLOCKED |

### couple_members table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-M-01 | SELECT own membership | User A | ALLOWED | BLOCKED |
| RLS-M-02 | SELECT partner membership | User A | ALLOWED | BLOCKED |
| RLS-M-03 | SELECT unrelated membership | User C | DENIED | BLOCKED |
| RLS-M-04 | INSERT membership | User A | DENIED (RPC-only, trigger-protected) | BLOCKED |
| RLS-M-05 | Third member insert (concurrency) | User A + User C | DENIED (two-member trigger) | BLOCKED |

### pair_invites table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-PI-01 | SELECT own invites | User A | ALLOWED | BLOCKED |
| RLS-PI-02 | INSERT own invite | User A | ALLOWED | BLOCKED |
| RLS-PI-03 | SELECT other user's invites | User C | DENIED | BLOCKED |

### pair_requests table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-PR-01 | SELECT sent requests | User A | ALLOWED (sender_id = auth.uid()) | BLOCKED |
| RLS-PR-02 | SELECT received requests | User A | ALLOWED (receiver_id = auth.uid()) | BLOCKED |
| RLS-PR-03 | INSERT request | User A | ALLOWED | BLOCKED |
| RLS-PR-04 | UPDATE request (not owner) | User C | DENIED | BLOCKED |

### messages table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-MSG-01 | SELECT couple messages | User A | ALLOWED (get_my_couple_id) | BLOCKED |
| RLS-MSG-02 | INSERT as sender | User A | ALLOWED (strict WITH CHECK) | BLOCKED |
| RLS-MSG-03 | DELETE own message (< 5 min) | User A | ALLOWED (security patch) | BLOCKED |
| RLS-MSG-04 | DELETE own message (> 5 min) | User A | DENIED (security patch) | BLOCKED |
| RLS-MSG-05 | DELETE partner's message | User B | DENIED | BLOCKED |

### memories table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-MEM-01 | SELECT couple memories | User A | ALLOWED | BLOCKED |
| RLS-MEM-02 | INSERT own memory | User A | ALLOWED (user_id = auth.uid()) | BLOCKED |
| RLS-MEM-03 | DELETE own memory | User A | ALLOWED (security patch) | BLOCKED |
| RLS-MEM-04 | DELETE partner's memory | User B | DENIED (security patch) | BLOCKED |
| RLS-MEM-05 | UPDATE favorite own memory | User A | ALLOWED (is_favorite only) | BLOCKED |

### app_notifications table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-N-01 | SELECT own notifications | User A | ALLOWED (recipient_id = auth.uid()) | BLOCKED |
| RLS-N-02 | UPDATE read_at (mark read) | User A | ALLOWED | BLOCKED |
| RLS-N-03 | UPDATE other's notifications | User B | DENIED | BLOCKED |
| RLS-N-04 | UPDATE with backdated read_at | User A | DENIED (1-minute tolerance) | BLOCKED |

### shared_locations table

| Test ID | Scenario | Actor | Expected Result | Status |
|---------|----------|-------|-----------------|--------|
| RLS-LOC-01 | SELECT couple locations | User A | ALLOWED (get_my_couple_id) | BLOCKED |
| RLS-LOC-02 | INSERT location | User A | DENIED (RPC-only) | BLOCKED |

## SECURITY DEFINER Function Test Matrix

### get_my_couple_id()

| Test ID | Scenario | Expected Result | Status |
|---------|----------|-----------------|--------|
| SDF-01 | Called by authenticated user | Returns caller's couple_id | BLOCKED |
| SDF-02 | Called by unauthenticated user | Returns NULL | BLOCKED |

### approve_pair_request(UUID)

| Test ID | Scenario | Expected Result | Status |
|---------|----------|-----------------|--------|
| SDF-02 | Called by receiver with valid request | Creates couple, adds both members | BLOCKED |
| SDF-03 | Called by non-receiver | DENIED (42501) | BLOCKED |
| SDF-04 | Concurrent calls for same request | Only one succeeds (advisory lock) | BLOCKED |

### finalize_pair_disconnect(UUID)

| Test ID | Scenario | Expected Result | Status |
|---------|----------|-----------------|--------|
| SDF-05 | Called by authenticated user | DENIED (service_role only) | BLOCKED |
| SDF-06 | Called by service_role with valid couple | Deletes couple, pair_invites | BLOCKED |

## Storage Policy Test Matrix

### avatars bucket

| Test ID | Scenario | Expected Result | Status |
|---------|----------|-----------------|--------|
| STG-A-01 | Upload to own path (< 5 MiB, image) | ALLOWED | BLOCKED |
| STG-A-02 | Upload to other user's path | DENIED | BLOCKED |
| STG-A-03 | Read own avatar | ALLOWED | BLOCKED |
| STG-A-04 | Read partner's avatar | ALLOWED | BLOCKED |
| STG-A-05 | Read unrelated user's avatar | DENIED | BLOCKED |
| STG-A-06 | Delete own avatar | ALLOWED | BLOCKED |

### chat-attachments bucket

| Test ID | Scenario | Expected Result | Status |
|---------|----------|-----------------|--------|
| STG-CA-01 | Upload to own couple path | ALLOWED | BLOCKED |
| STG-CA-02 | Read couple's attachments | ALLOWED | BLOCKED |
| STG-CA-03 | Delete own attachment | ALLOWED | BLOCKED |
| STG-CA-04 | Delete other user's attachment | DENIED | BLOCKED |

### memories bucket

| Test ID | Scenario | Expected Result | Status |
|---------|----------|-----------------|--------|
| STG-M-01 | Upload to own couple path | ALLOWED | BLOCKED |
| STG-M-02 | Read couple's memories | ALLOWED | BLOCKED |
| STG-M-03 | Delete own memory object | ALLOWED | BLOCKED |
| STG-M-04 | Delete other user's memory object | DENIED | BLOCKED |

## Test Execution Status

| Category | Total | BLOCKED | Reason |
|----------|-------|---------|--------|
| RLS table tests | 26 | 26 | No local Supabase instance |
| SECURITY DEFINER tests | 6 | 6 | No local Supabase instance |
| Storage tests | 15 | 15 | No local Supabase instance |
| **Total** | **47** | **47** | Docker not installed |
