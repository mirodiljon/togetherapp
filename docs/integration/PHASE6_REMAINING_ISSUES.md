# Phase 6 Remaining Issues — Together V2 Beta

## P0 — Critical Issues

None remaining. All P0 security issues resolved in canonical baseline migration.

## P1 — High Issues

| ID | Issue | Description | Disposition |
|----|-------|-------------|-------------|
| P1-01 | Local Supabase testing unavailable | Docker not installed, cannot run `supabase start` | BLOCKED — Install Docker Desktop, then run `supabase start` and execute RLS/security tests |
| P1-02 | Google Maps API key configuration | Web maps require GOOGLE_MAPS_API_KEY environment variable | PENDING — Configure via `--dart-define=GOOGLE_MAPS_API_KEY=...` for web builds |
| P1-03 | 46 integration scenarios not executed | All backend-dependent scenarios require live Supabase | DEFERRED — Execute against live/staging Supabase environment |

## P2 — Medium Issues

| ID | Issue | Description | Disposition |
|----|-------|-------------|-------------|
| P2-01 | Raw error details in catch blocks | `resetPassword()` generic catch interpolates raw `$e` | DEFERRED — Fix in future phase. Does not expose credentials (authErrorMessage maps errors safely) |
| P2-02 | Pre-existing analyzer warnings | 14 warnings, 5 infos (unused variables, imports, etc.) | DEFERRED — Cosmetic only, does not affect functionality |
| P2-03 | No Edge Functions | `supabase/functions/` directory not part of canonical baseline | DEFERRED — Push notifications, storage cleanup Edge Functions not in scope |
| P2-04 | No seed.sql | `config.toml` references `./seed.sql` but file doesn't exist | DEFERRED — Create seed.sql for local development |
| P2-05 | Flutter web location limitations | Browser location only works while tab is open | DOCUMENTED — Platform limitation, not a bug |
| P2-06 | Invite code entropy (~30 bits) | 6-char base32 code, 10-minute expiry | ACCEPTED — Sufficient for beta with advisory locking and expiry |

## Backend Dependencies

| Item | Status | Notes |
|------|--------|-------|
| Supabase CLI | Available | v3.0.0 installed |
| Docker | NOT available | Required for local Supabase instance |
| PostgreSQL client | Available | v18.6 installed |
| Local Supabase instance | Cannot start | Docker required for `supabase start` |
| Edge Functions | Not in scope | `supabase/functions/` not part of canonical baseline |

## Security Validation — Cannot Complete

The following security validations require a live Supabase instance and cannot be completed in this environment:

1. RLS cross-pair isolation tests (User A cannot access User C's data)
2. Pairing concurrency tests (two-member limit under race conditions)
3. Storage policy tests (path traversal, MIME enforcement)
4. RPC authorization tests (unauthorized access to SECURITY DEFINER functions)
5. Negative tests (all unauthorized access scenarios)

## Next Actions (Priority Order)

1. Install Docker Desktop, start local Supabase, execute RLS and security tests
2. Configure GOOGLE_MAPS_API_KEY for web maps
3. Execute 46 integration scenarios against live/staging Supabase
4. Review Privacy Policy and Terms of Service drafts
5. Fix P2-01 raw error details in catch blocks (optional, cosmetic security improvement)
