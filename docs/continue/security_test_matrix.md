# Security Test Matrix — Together App

**Status:** All tests **NOT EXECUTED**.  
No local Supabase CLI or Docker is available in this environment, so tests cannot run against a local Supabase instance. Execution requires a live Supabase project (remote or local via Supabase CLI/Docker) and authenticated test accounts.

---

## Key

| Label | Meaning |
|-------|---------|
| CONFIRMED | Test has been executed and passed against the live/local Supabase instance |
| LIKELY | Test is expected to pass based on code review, schema, and RLS policies, but has not been executed |
| UNVERIFIED | Test outcome is unknown; code review and execution evidence are both absent |

---

## Executive Summary

This document is the security test matrix for the Together app (Flutter frontend + Supabase backend). The test areas below cover Row Level Security (RLS), data mutation controls, notification state, Storage path isolation, Edge Function authorization, location consent, Realtime channel filtering, and the pairing flow.

**All tests are currently marked NOT EXECUTED.** The local environment lacks the Supabase CLI and Docker, so no local Supabase instance is available to execute integration/security tests against. All listed test areas carry an initial status of **UNVERIFIED** pending execution against a live Supabase project.

---

## Test Areas

| ID | Test Area | Description | Status |
|----|-----------|-------------|--------|
| A | RLS cross-pair isolation | Verify user from Pair 1 cannot read/write rows owned by Pair 2 (profiles, pairs, messages, memories, notifications, locations) | UNVERIFIED |
| B | Same-pair access | Verify users within the same pair can access shared rows (pair membership, messages, memories visible to both members) | UNVERIFIED |
| C | Messages DELETE | Verify message DELETE is restricted: sender can delete own messages; receiver/cannot delete others' messages; orphan cleanup behavior | UNVERIFIED |
| D | Memories DELETE | Verify memory DELETE is restricted to the memory creator/pair owner; other pair member or external user cannot delete | UNVERIFIED |
| E | Notification read_at | Verify `read_at` timestamp only settable by the notification recipient; sender/cross-pair cannot mark read | UNVERIFIED |
| F | Storage path isolation | Verify Storage objects are scoped by pair/user path prefix; cross-pair or unauthenticated download/upload is rejected | UNVERIFIED |
| G | Cleanup Edge Function `verify_jwt=false` | Verify the cleanup Edge Function requires a valid JWT; `verify_jwt=false` invocation must be rejected (no anonymous cleanup) | UNVERIFIED |
| H | Location consent | Verify location sharing requires explicit consent; location rows only writable by consenting user; consent revocation stops updates | UNVERIFIED |
| I | Realtime filtering | Verify Realtime broadcasts/subscriptions are filtered by RLS; users only receive changes for rows they are authorized to read | UNVERIFIED |
| J | Pairing flow | Verify pair creation/invite flow: invitee cannot access pair data until accepting; pair rows RLS-scoped to members only | UNVERIFIED |

---

## Test Execution Constraints

1. **No local Supabase CLI / Docker** — cannot spin up a local Supabase stack; tests must run against a remote/provisioned Supabase project.
2. **No service_role key in Flutter** — all frontend tests must use `anon` key with authenticated user sessions; never embed `service_role`.
3. **No cross-pair data access** — one paired user must never be able to access another pair's data under any test condition.
4. **Location consent required** — location tests must exercise explicit opt-in/opt-out; no hidden or automatic location tracking may be tested or implemented.
5. **No destructive data overwrite** — tests must not overwrite or delete existing production data without explicit approval; use dedicated test pairs/users.
6. **Supabase Auth required** — every test must run with a valid, authenticated Supabase Auth session (anon key).

---

## Recommended Execution Approach

1. Provision a dedicated Supabase test project (remote) or install Supabase CLI + Docker locally.
2. Apply all database migrations and confirm RLS is enabled on every table.
3. Create test users via Supabase Auth and organize them into test pairs (Pair 1, Pair 2, etc.).
4. Execute tests A–J using authenticated `anon` key clients for each test user.
5. For each test, record CONFIRMED / LIKELY / UNVERIFIED with evidence (SQL, screenshots, logs).
6. Re-test after any schema, RLS policy, or Edge Function change.

---

## Pass/Fail Criteria per Severity

| Severity | Pass Criteria | Fail Criteria |
|----------|---------------|---------------|
| Critical | Cross-pair isolation holds for all tables; unauthenticated requests rejected; cleanup Edge Function requires JWT | Any cross-pair data leak; unauthenticated access succeeds; `verify_jwt=false` bypass allows cleanup |
| High | Same-pair access works for authorized members; DELETE restricted to owner; `read_at` only settable by recipient | Same-pair authorized access blocked; non-owner DELETE succeeds; sender can set `read_at` |
| Medium | Storage path isolation enforced; location consent required and honored; Realtime filtered by RLS | Storage cross-path access; location written without consent; Realtime leaks unauthorized rows |
| Low | Pairing flow gated on acceptance; invitee has no access until accept | Invitee accesses pair data before accepting invite |

**Release gate:** No Critical or High failures permitted. Medium failures require a remediation plan before release.

