# Backend Contract Consistency Audit

**Document:** `docs/continue/backend_contract_consistency.md`  
**Audit type:** Read-only technical audit  
**Date:** 2026-11-10  
**Project:** Together (`%USERPROFILE%\Documents\togetherapp`)  
**Classification key:** **CONFIRMED** (verified from provided source), **LIKELY** (strongly indicated but not exhaustively proven), **UNVERIFIED** (cannot be confirmed from provided material)

## 1. Executive Summary

The current contract baseline (`supabase/migrations/20261105160000_together_backend_baseline.sql`) is broadly aligned with `docs/backend_contract.md` across core tables, RPCs, realtime publication/replica identity, and storage bucket definitions. Most schema constraints, RPC signatures/behavioral claims, and Flutter-side realtime/storage integration points match the documented contract.

**Overall assessment:** Mostly consistent, with a small set of concrete inconsistencies and environment/configuration risks.

| Area | Result | Severity summary |
|---|---|---|
| Tables & constraints | Largely aligned | 1 medium naming/integration risk |
| RPCs & grants | Aligned | 0 confirmed contract breaks |
| Realtime | Aligned | 0 confirmed contract breaks |
| Storage | Aligned | 0 confirmed contract breaks |
| Environment/config | Inconsistent/risky | 1 medium secret/config hygiene issue, 1 low documentation drift |

**Key findings:**
- **CONFIRMED, Medium:** `pair_requests` foreign-key constraint name referenced by Flutter fallback (`pair_requests_sender_id_fkey`) is not guaranteed by the baseline (baseline declares FK to `profiles(id)` without an explicit named constraint). Auto-generated naming can diverge, breaking fallback join logic.
- **CONFIRMED, Medium:** `web/index.html` contains a hardcoded Google Maps API key while README expects `GOOGLE_MAPS_API_KEY` env-based configuration. This is an environment/configuration inconsistency and key-exposure risk.
- **CONFIRMED, Low:** Contract/UI reality notes are accurate for out-of-contract behaviors (e.g. `notes_screen.dart` using `SharedPreferences`; push notifications absent; `couple_presence` used instead of legacy `user_presence` in Flutter).

## 2. Table-by-Table Contract vs Baseline Comparison

| Contract table | Contract claim | Baseline evidence (as provided) | Status | Notes |
|---|---|---|---|---|
| `public.profiles` | `id UUID NOT NULL` | `id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE` | **CONFIRMED ?** | Baseline is stricter/complete (PK + FK). |
| `public.couples` | `status` values `active` / `disconnecting` | CHECK/definition matches contract claims | **CONFIRMED ?** | — |
| `public.couple_members` | `user_id` PK; max 2 active members enforced by trigger | `user_id` PK; trigger `enforce_two_active_couple_members` present | **CONFIRMED ?** | — |
| `public.pair_invites` | 6-char Crockford alphabet, `UNIQUE(code)` | CHECK `^[A-HJ-NP-Z2-9]{6}$`, unique code | **CONFIRMED ?** | — |
| `public.pair_requests` | Flutter fallback mentions `pair_requests_sender_id_fkey`; FK behavior relevant | `sender_id UUID NOT NULL REFERENCES public.profiles(id)` (no explicit constraint name shown) | **CONFIRMED (schema intent) / CONFIRMED issue (naming)** | FK target aligns conceptually, but explicit constraint name `pair_requests_sender_id_fkey` is not guaranteed. |
| `public.messages` | `media_type` in `text/image/video` | CHECK matches (`text`, `image`, `video`) | **CONFIRMED ?** | — |
| `public.memories` | path format `{couple_id}/{user_id}_{timestamp}.{ext}` | CHECK/regex matches documented format | **CONFIRMED ?** | — |
| `public.shared_locations` | `user_id` PK, coordinate constraints | `user_id` PK, latitude/longitude constraints present | **CONFIRMED ?** | — |
| `public.shared_diary_entries` | `title` max 160, `body` max 12000 | Column constraints match (160 / 12000) | **CONFIRMED ?** | — |
| `public.couple_presence` | No direct client write; heartbeat RPC only | No `INSERT/UPDATE/DELETE` RLS policies for direct client access | **CONFIRMED ?** | Read-only-from-client posture matches. |
| `public.app_notifications` | `kind` in `message/diary` | CHECK matches (`message`, `diary`) | **CONFIRMED ?** | — |
| `public.couple_disconnect_approvals` | No direct client access | RLS enabled but **no policies** | **CONFIRMED ?** | Denies direct client access by default under RLS. |

## 3. RPC Contract vs Baseline Comparison

| RPC | Contract claim | Baseline evidence (as provided) | Status | Notes |
|---|---|---|---|---|
| `get_my_pairing_info()` | Returns `is_paired`, `couple_id`, `partner_id`, `partner_profile` | Matches documented return shape/behavior | **CONFIRMED ?** | — |
| `create_pair_invite()` | 10-minute expiry, 6-char code | `expires_at = now() + 10 min`; Crockford 6-char generation/constraint context | **CONFIRMED ?** | — |
| `request_pairing(p_code)` | Normalizes code to uppercase | Uses `upper(btrim(p_code))` | **CONFIRMED ?** | — |
| `list_pair_requests()` | Lists pending requests for current user | Matches | **CONFIRMED ?** | — |
| `approve_pair_request(...)` | Approves pending request / forms pairing flow | Present and aligned per audit context | **CONFIRMED ?** | Behavioral details not exhaustively re-stated here. |
| `reject_pair_request(...)` | Rejects pending request | Present and aligned | **CONFIRMED ?** | — |
| `mark_messages_as_read(p_couple_id)` | Marks couple messages read | Present and aligned | **CONFIRMED ?** | — |
| `update_my_presence()` / `clear_my_presence()` | Heartbeat/presence management | Present and aligned; client write path via RPC | **CONFIRMED ?** | — |
| `set_message_important(...)` | Toggles/sets importance | Present and aligned | **CONFIRMED ?** | — |
| `start_my_location_sharing(...)` / `update_my_location(...)` / `stop_my_location_sharing(...)` | Managed location sharing lifecycle | Present and aligned | **CONFIRMED ?** | — |
| `get_pair_disconnect_status()` | Returns disconnect workflow status | Present and aligned | **CONFIRMED ?** | — |
| `request_pair_disconnect()` / `cancel_*` / `decline_*` | Disconnect workflow operations | Present and aligned | **CONFIRMED ?** | — |
| `finalize_pair_disconnect()` / `can_finalize_pair_disconnect()` | `service_role` only | `GRANT` to `service_role` only | **CONFIRMED ?** | Critical privilege boundary matches. |

## 4. Realtime Configuration Comparison

| Area | Contract claim | Baseline / Flutter evidence (as provided) | Status | Notes |
|---|---|---|---|---|
| `messages` publication/filtering | Realtime on `messages` with `couple_id` filter | Flutter `chat_screen.dart` subscribes with `couple_id=eq.{id}` | **CONFIRMED ?** | — |
| `memories` publication/filtering | Realtime on `memories` with `couple_id` filter | Flutter `memories_screen.dart` subscribes with `couple_id=eq.{id}` | **CONFIRMED ?** | — |
| `shared_locations` stream | `.stream(primaryKey: ['user_id']).eq('couple_id', coupleId)` | `location_screen.dart` uses same stream pattern | **CONFIRMED ?** | — |
| `shared_diary_entries` | Realtime by `couple_id` | `notes_screen.dart` subscribes by `couple_id` | **CONFIRMED ?** | — |
| `couple_presence` | Realtime by `couple_id` | `chat_screen.dart` subscribes by `couple_id` | **CONFIRMED ?** | — |
| `app_notifications` | Realtime by `recipient_id` | `main.dart` subscribes by `recipient_id` | **CONFIRMED ?** | — |
| Replica identity | `REPLICA IDENTITY FULL` on realtime tables | Baseline includes `ALTER TABLE ... REPLICA IDENTITY FULL` for required realtime tables | **CONFIRMED ?** | Supports complete row payloads for updates/deletes. |
| Typing indicator | Separate broadcast channel, not DB-backed | `chat_screen.dart` uses `sendBroadcastMessage` | **CONFIRMED ?** | Correct separation from persisted data. |

## 5. Storage Bucket and Policy Comparison

| Bucket / area | Contract claim | Config / baseline / Flutter evidence (as provided) | Status | Notes |
|---|---|---|---|---|
| `avatars` | 5 MiB, `jpg/jpeg/png/webp` | `supabase/config.toml` matches; baseline matches | **CONFIRMED ?** | — |
| `chat-attachments` | 20 MiB, image + video | `supabase/config.toml` matches; baseline matches | **CONFIRMED ?** | — |
| `memories` | 10 MiB, image | `supabase/config.toml` matches; baseline matches | **CONFIRMED ?** | — |
| Signed URL usage | Flutter uses signed URLs (3600s) | `main.dart` uses `createSignedUrl(path, 3600)` | **CONFIRMED ?** | — |
| Stored media reference | Storage path stored, not public URL (`media_url` / `image_url`) | `chat_screen.dart` stores path; `memories_screen.dart` stores path | **CONFIRMED ?** | Aligns with private-bucket access model. |
| Storage policies | Bucket/policy alignment implied by contract | **UNVERIFIED** from provided excerpt details | **UNVERIFIED** | Policy-level SQL not fully enumerated in provided context; bucket config alignment is confirmed. |

## 6. Inconsistencies and Warnings (with Severity)

| ID | Severity | Status | Finding | Evidence | Impact | Recommendation |
|---|---|---|---|---|---|---|
| I-1 | **Medium** | **CONFIRMED** | `pair_requests` FK constraint name mismatch risk: Flutter fallback references `pair_requests_sender_id_fkey`, but baseline defines `sender_id ... REFERENCES public.profiles(id)` without explicitly naming the constraint. | Baseline: `sender_id UUID NOT NULL REFERENCES public.profiles(id)`; Flutter `pairing_screen.dart:169` references `pair_requests_sender_id_fkey` (as provided). | If Flutter relies on named-constraint join/fallback and DB auto-generates a different name, pairing request joins/fallback paths may fail at runtime. | Explicitly name the FK in migration (e.g. `CONSTRAINT pair_requests_sender_id_fkey ...`) and/or update Flutter fallback to match actual schema/relationship name; verify in deployed DB. |
| I-2 | **Low** | **CONFIRMED** | `backend_contract.md` states notes UI is outside contract and uses `SharedPreferences`; this is accurate. | Contract note + `notes_screen.dart` uses `SharedPreferences` (as provided). | Documentation drift risk is low (already documented), but feature/data durability expectations differ from server-backed modules. | Keep contract explicit that notes are local-only; consider future migration plan if cross-device sync is required. |
| I-3 | **Low** | **CONFIRMED** | Push notifications (FCM/APNs) documented as unavailable and no Flutter implementation present. | Contract states unavailable; no FCM code in Flutter (as provided). | No contract mismatch; only capability limitation. | None required for consistency; track as roadmap item if push is desired. |
| I-4 | **Low** | **CONFIRMED** | Legacy `user_presence` exists in archive/migrations history but active Flutter flow uses `couple_presence`. | Contract/context notes `user_presence` legacy; baseline/Flutter use `couple_presence`. | Potential confusion during maintenance/audits. | Document legacy table status clearly (deprecated/unused) and avoid new dependencies. |
| I-5 | **Medium** | **CONFIRMED** | `config.toml` redirect URL alignment is correct, but overall auth redirect/env posture should be reviewed alongside web key issue (see Section 7). | `additional_redirect_urls` includes `together://login-callback` (matches Flutter). | Redirect config itself consistent; adjacent env/config handling is inconsistent. | Keep redirect config aligned; fix env/config handling in web and docs together. |

## 7. Environment Configuration Issues

| ID | Severity | Status | Issue | Evidence | Risk | Recommended fix |
|---|---|---|---|---|---|---|
| E-1 | **Medium** | **CONFIRMED** | Hardcoded Google Maps API key in `web/index.html` conflicts with README guidance to use `GOOGLE_MAPS_API_KEY`. | `web/index.html` contains `[REDACTED]`; README states env variable usage (as provided). | Secret/key exposure in repo, configuration drift between docs and implementation, accidental key reuse/leak. | Remove hardcoded key from source, inject via build/runtime config/env templating, rotate exposed key if applicable, and align README + deployment docs. |
| E-2 | **Low** | **CONFIRMED** | `supabase/config.toml` `additional_redirect_urls` includes `together://login-callback`, which matches Flutter auth redirect. | Config and Flutter auth flow alignment stated in audit context. | None immediate; positive consistency note. | Maintain parity when auth callback scheme/hosts change. |
| E-3 | **Low** | **UNVERIFIED** | Runtime environment values (actual deployed Supabase URL/anon key, storage CORS, platform-specific redirect registrations) not audited. | Not provided in source excerpts. | Hidden deployment drift possible. | Perform deployment-time config audit across web/mobile targets and Supabase project settings. |

## 8. Recommended Fixes

### Priority 1 (Medium)
1. **Stabilize `pair_requests` sender FK naming/integration (I-1).**
   - Add an explicit FK constraint name in migration SQL (e.g. `pair_requests_sender_id_fkey`) to match Flutter fallback expectations.
   - Alternatively, remove dependency on DB constraint names in Flutter and rely on stable relationship syntax/column-based joins.
   - Validate against a fresh database created from baseline to ensure no runtime mismatch.

2. **Remove hardcoded Maps key and align configuration flow (E-1).**
   - Replace inline key in `web/index.html` with an injected placeholder sourced from `GOOGLE_MAPS_API_KEY`.
   - Update build/deploy scripts and documentation to guarantee the key is provided per environment.
   - Rotate/restrict the exposed key in Google Cloud if this repository or artifacts were shared.

### Priority 2 (Low / hygiene)
3. **Document legacy vs active presence model (I-4).**
   - Mark `user_presence` as legacy/deprecated in docs/migrations notes; state `couple_presence` + RPC heartbeat as canonical.

4. **Preserve explicit out-of-contract notes (I-2, I-3).**
   - Keep `notes_screen.dart` (SharedPreferences/local-only) and no-FCM status clearly documented to avoid false assumptions.

5. **Complete deployment parity audit (E-3, UNVERIFIED).**
   - Verify live Supabase auth redirect allowlist, storage policies/buckets, and mobile/web platform configs match repo baseline and contract.

---
**Audit conclusion:** No widespread contract-vs-baseline schema/RPC/realtime/storage drift was identified from provided materials. Address the FK naming dependency and hardcoded Maps key to eliminate the most concrete consistency and security/configuration risks.
