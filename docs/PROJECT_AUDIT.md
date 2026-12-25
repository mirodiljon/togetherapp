# Together Flutter + Supabase Project Audit

> **Tarixiy hisobot.** Backend bo‘yicha hozirgi manba
> [`security_audit.md`](./security_audit.md) va
> [`backend_contract.md`](./backend_contract.md). Bu hisobotdagi eski
> migration yo‘llari [`../supabase/migrations_archive/`](../supabase/migrations_archive/)
> ichiga ko‘chirilgan; eski SQL’larni yangi bazaga qo‘lda qo‘llamang.

**Audit date:** 2026-11-05  
**Scope:** Static inspection of the Flutter application, Supabase migrations and
configuration, SQL setup documents, and repository tests.  
**Change boundary:** This audit did not connect to or modify a Supabase
database, and did not change application code or project configuration. This
report is the only file created for the audit. No credentials or key values are
included.

## Executive summary

The repository contains usable Flutter screens and several working-looking
Supabase integrations, but it does not contain a complete, reproducible
database baseline. Several core tables and pairing functions are referenced
from the application or described in manually-run SQL documents, but are not
created by the checked-in migrations. The deployed Supabase schema and applied
migration state could not be inspected, so whether those features work in the
live project is **UNKNOWN**.

The clearest feature gaps are:

- The “Eslatmalar” screen stores notes in device preferences. It is not a
  shared, server-backed diary.
- Presence has a database migration, but no Flutter client integration was
  found. The presence helper can return another user's presence by arbitrary
  user ID and is `SECURITY DEFINER`.
- Push notifications and important/pinned messages are not implemented in the
  inspected source.
- Pairing depends on SQL in a docs file rather than versioned migrations;
  competing SQL documents use inconsistent pair-request column names.
- The SQL RLS test does not set the database role to `authenticated`, and its
  third-member test catches its own “test failed” exception. It therefore
  cannot be relied on to prove the stated controls.

## 1. Inspection boundaries and evidence

Inspected:

- Flutter sources under `lib/`, including authentication/home/profile,
  pairing, chat, memories, notes, location, theme, and location service.
- All seven checked-in files under `supabase/migrations/`, `supabase/config.toml`,
  and `supabase/tests/test_rls_security.sql`.
- SQL setup documents under `docs/`, the README, Android manifest/build setup,
  web entry point, `pubspec.yaml`, and the widget test.

Not verified:

- The live Supabase catalog, deployed RLS policies, actual Storage bucket
  visibility/policies, migration history, Auth dashboard settings, Realtime
  publication, or production secrets. No database connection/query was made.
- Whether SQL setup documents have ever been applied. Treat any corresponding
  live functionality as **UNKNOWN** until checked against the project's
  Supabase dashboard or a read-only schema dump.
- Android device behavior, real-user pairing, offline recovery, upload limits,
  and two-account authorization. No integration/device tests were run for this
  audit.

## 2. Flutter frontend inventory

| Area | Source | Current implementation |
|---|---|---|
| Welcome and authentication | [`lib/welcome_screen.dart`](../lib/welcome_screen.dart), [`lib/main.dart`](../lib/main.dart) | Welcome, email/password registration and login, password reset, auth-state gate. |
| Home and profile | [`lib/main.dart`](../lib/main.dart) | Profile and partner lookup, profile editing, avatar upload, theme toggle, sign-out, pairing disconnect flow, tab navigation. |
| Pairing | [`lib/pairing_screen.dart`](../lib/pairing_screen.dart) | Invite code creation, code submission, incoming request approval/rejection, pairing status. |
| Chat | [`lib/chat_screen.dart`](../lib/chat_screen.dart) | Message list/send/delete, realtime Postgres changes, typing broadcast, image/video attachment upload, signed attachment URLs, read receipts. |
| Location | [`lib/location_screen.dart`](../lib/location_screen.dart), [`lib/location_sharing_service.dart`](../lib/location_sharing_service.dart) | Consent-driven start/stop, map, couple location stream, stale indicator, Android foreground notification/service, web page-lifetime sharing. |
| Memories/gallery | [`lib/memories_screen.dart`](../lib/memories_screen.dart) | Photo upload, captions/date, favorites, delete, realtime refresh, private signed URL display. |
| Notes/diary-like screen | [`lib/notes_screen.dart`](../lib/notes_screen.dart) | Create/read/delete notes in `SharedPreferences`, keyed by local Supabase user ID. No server synchronization. |
| Shared UI/theme | [`lib/core/theme/app_theme.dart`](../lib/core/theme/app_theme.dart), [`lib/shared/widgets/together_components.dart`](../lib/shared/widgets/together_components.dart) | Light/dark theme and reusable UI components. No repository/data layer was found. |

Most feature screens query Supabase directly rather than going through a
repository abstraction. `LocationSharingService` is the main backend-facing
service class. Flutter tests cover a welcome-screen smoke test, auth error
mapping, note serialization, and location parsing/freshness; they do not
exercise Supabase, RLS, Storage, or two-user flows.

The app sets locale to Uzbek. English is listed as supported, but no language
selector or localization resource files were found; English localization is
therefore not implemented. The theme names Inter, but no Inter font assets or
font declaration are configured in `pubspec.yaml`; actual Inter rendering is
not established.

## 3. Feature-by-feature status

### Authentication and account/profile

- **Frontend status:** Email/password sign-up and sign-in, password reset,
  auth-state routing, profile creation-on-first-load and profile update are
  present. Avatar upload uses the `avatars` bucket and signed reads.
- **Backend status:** Supabase Auth is enabled in the local config. A profile
  RLS policy appears in the pairing setup SQL, but the profile table definition
  is absent from the checked-in migration chain. No avatar bucket/policies were
  found in the reviewed SQL.
- **Integration status:** Auth and profile/avatar screens call Supabase
  directly. Live success and deployed configuration are **UNKNOWN**.
- **Security status:** No service-role key reference was found in the inspected
  Flutter/backend sources; exact client configuration values are intentionally
  omitted. Profile/avatar access controls cannot be verified without the
  baseline schema and live Storage policies. `supabase/config.toml` disables
  email confirmation locally; its local redirect allow-list does not show the
  `together://login-callback` URI used by the app. Cloud Auth configuration is
  **UNKNOWN**.
- **Missing components:** Versioned profile schema and policy migration, avatar
  bucket creation and access policies, consistent redirect allow-list,
  and verification/resend flow if email confirmation is enabled in production.
- **Recommended next steps:** Add profile and avatar setup to migrations; test
  self/partner/unrelated-user access; reconcile Auth confirmation and redirect
  settings with the app deep link.

### Pairing and invitation codes

- **Frontend status:** Generates a code, accepts a code, lists requests,
  approves/rejects requests, and reads pairing state. A fallback direct query
  is attempted when pairing RPC calls fail.
- **Backend status:** Pairing helpers, policies, and RPC implementations are in
  [`docs/complete_pairing_and_rls_fix.sql`](./complete_pairing_and_rls_fix.sql)
  and related setup documents, not in the checked-in migration chain. No
  `CREATE TABLE` definitions for `couples`, `couple_members`, `pair_invites`,
  or `pair_requests` were found in the inspected migrations. Their live
  definitions and constraints are **UNKNOWN**.
- **Integration status:** The frontend calls `create_pair_invite`,
  `request_pairing`, `list_pair_requests`, `approve_pair_request`,
  `reject_pair_request`, and `get_my_pairing_info`. This requires matching
  manually configured database objects; deployed availability is **UNKNOWN**.
- **Security status:** The documented invite generator derives a six-character
  code from `MD5(RANDOM()...)` (24 bits of displayed hexadecimal space), with
  a 10-minute expiry. No rate limit for invite guessing or request creation is
  defined in the inspected SQL. The documented two-member trigger counts rows
  but does not serialize concurrent inserts. Pair approval also checks
  membership before inserting without locking the requests/users. Without
  unique constraints or equivalent locking in the unknown base schema,
  concurrent requests/approvals can violate the “exactly one active pair per
  user / exactly two people” invariant.
- **Missing components:** Versioned base schema, atomic concurrency-safe
  pairing, server-enforced rate limits, tests for simultaneous approvals and
  repeated/expired invite requests, and reconciliation of conflicting SQL
  definitions.
- **Recommended next steps:** Migrate pairing tables and RPCs into versioned
  migrations; enforce one active membership per user and max two members with
  concurrency-safe database constraints/locking; use cryptographically secure
  invite generation and throttling; test both users and unrelated users.

### Chat, delivery/read receipts, and attachments

- **Frontend status:** Text chat, realtime message updates, typing broadcast,
  media selection, own-message deletion, and read status indicators exist.
  Chat is loaded without pagination.
- **Backend status:** `messages` is created in
  [`supabase/migrations/20261104220200_messages.sql`](../supabase/migrations/20261104220200_messages.sql).
  It references `couples` and `auth.users`. Couple-scoped select/insert/delete
  policies and message publication are present. The following migration
  restricts read-receipt updates through `mark_messages_as_read` and creates a
  private `chat-attachments` bucket with couple-folder upload/read policies.
- **Integration status:** The Flutter screen uses `messages`, the
  `mark_messages_as_read` RPC, `chat-attachments`, Postgres Changes and a
  typing broadcast. This is a real integration path, but successful deployment
  is **UNKNOWN** until the baseline tables and migrations are verified.
- **Security status:** Message policies scope reads to the active couple and
  inserts to the sender and their active couple. Read receipts are updated by
  a security-definer RPC with an explicit caller/couple check. Attachment paths
  are scoped by the first storage folder segment. The attachment bucket has no
  delete policy in the checked-in migration; deleting a message from the UI
  does not delete its stored media, so orphaned private objects can remain.
- **Missing components:** Attachment cleanup, pagination/history limits,
  delivery semantics distinct from read receipts, and an important/pinned
  message field or UI. `is_deleted` and the schema's audio/file types are not
  implemented in the inspected UI.
- **Recommended next steps:** Add safe attachment deletion/cleanup and
  authorization tests; paginate messages; define a retention policy; decide
  and implement important-message behavior if still in scope.

### Presence / online and last seen

- **Frontend status:** No code under `lib/` calls `user_presence`,
  `upsert_my_presence`, `mark_user_offline`, or
  `partner_presence_summary`. The reusable online indicator accepts a bool,
  but it is not connected to a presence data source.
- **Backend status:** `user_presence` and helper functions are defined in
  [`supabase/migrations/20261104220000_add_presence_and_last_seen.sql`](../supabase/migrations/20261104220000_add_presence_and_last_seen.sql).
  The table has a unique user row, optional pair ID, status, timestamps, and a
  session ID. It has own-row management policies and an own/partner select
  policy. It is not added to the Realtime publication in this migration.
- **Integration status:** Backend schema only in this repository; no app
  integration was found. User-visible online/offline status is not implemented.
- **Security status:** **High-risk SQL finding:** `partner_presence_summary`
  is `SECURITY DEFINER`, accepts any `p_partner_id`, and does not check that
  the caller is authenticated or paired with that user. The migration does
  not revoke default function execution from `PUBLIC` or restrict this function
  to `authenticated`. If applied with PostgreSQL's normal function execution
  defaults, callers can query presence/last-seen for arbitrary user IDs,
  bypassing table RLS. Actual deployed grants are **UNKNOWN**.
- **Missing components:** Authorization-scoped partner lookup, explicit RPC
  grants/revokes, frontend heartbeat/lifecycle integration, realtime or
  polling behavior, and stale-presence tests.
- **Recommended next steps:** Restrict the presence RPC to the authenticated
  caller's actual partner and reject unauthenticated callers; revoke broad
  execute grants; wire lifecycle/heartbeat behavior and test app termination,
  disconnect, reconnect, and cross-pair reads.

### Live location

- **Frontend status:** Explicit per-user opt-in/out, OS permission checks,
  persistent Android foreground notification, map display, and stale-location
  labeling are present. The web client updates only while the page is open.
- **Backend status:** `shared_locations` stores one row per user, a couple ID,
  optional validated coordinates, and update time. RLS select is couple
  scoped; direct table privileges are revoked and explicit
  start/update/stop security-definer RPCs are granted to authenticated users.
  The migration adds `shared_locations` to Realtime.
- **Integration status:** The client calls the three RPCs and subscribes to
  the couple-filtered location stream. This path is implemented; applied/live
  behavior is **UNKNOWN**.
- **Security status:** The SQL validates coordinate ranges, derives the
  caller's couple server-side, and limits update/stop to the caller's row.
  The UI requires explicit user action and shows locations older than two
  minutes as stale. No hidden location path was found. A stopped service whose
  server cleanup fails can leave a stale database row; the UI labels old
  coordinates stale, but the server does not automatically expire/delete old
  rows. Android service behavior was not device-tested.
- **Missing components:** Automated stale-row retention/cleanup, permission
  revocation/offline/restart tests, and end-to-end testing on two Android
  devices. Web and non-Android background behavior is limited or **UNKNOWN**.
- **Recommended next steps:** Add backend stale-location cleanup/retention and
  verify the explicit sharing state after app restart, sign-out, permission
  revocation, network loss, and pair disconnect.

### Diary / notes

- **Frontend status:** The notes UI supports create/list/delete and stores data
  in `SharedPreferences`, keyed by the local authenticated user ID.
- **Backend status:** No diary table, RPC, RLS policy, or diary migration was
  found.
- **Integration status:** Local-only. Notes are not shared with the partner,
  do not sync between devices, and do not reach Supabase.
- **Security status:** The app scopes the preference key per user, but
  `SharedPreferences` is not a server-side private store and no encrypted
  storage was configured. Device backup/extraction behavior is platform
  dependent and was not verified.
- **Missing components:** Shared diary schema, couple membership RLS, realtime
  or synchronization, conflict/offline policy, and authorization tests.
- **Recommended next steps:** Create a couple-scoped diary backend with RLS and
  conflict-safe sync; retain an explicit offline cache only if encrypted and
  reconciled with server state.

### Shared memories and image uploads

- **Frontend status:** The gallery uploads a selected image, writes a memory
  row, loads records, toggles favorites, deletes rows, refreshes realtime
  changes, and requests signed URLs for viewing.
- **Backend status:** The `memories` table, indexes, policies and Realtime
  setup are in [`docs/supabase_memories_schema.sql`](./supabase_memories_schema.sql),
  not in the checked-in database migrations. The later private-storage
  migration changes the bucket to private and limits object insert/read/delete
  to the active couple's folder. Whether both scripts are applied is
  **UNKNOWN**.
- **Integration status:** Gallery metadata and objects use Supabase. Client
  writes storage paths and requests signed URLs. The UI refreshes records on
  Realtime events.
- **Security status:** The docs script now declares a private bucket and
  pair-scoped object policies. The security migration converts prior public
  URL paths where present. Existing public copies, historical URLs, and any
  additional permissive policies in the live project cannot be assessed
  statically. Upload extension/content type and file-size validation are not
  enforced in the Flutter code beyond platform/global Storage limits.
- **Missing components:** The table is absent from the migration chain;
  authorization tests for data and objects; MIME/size limits; object deletion
  when a memory is deleted; and production-policy inventory to detect
  unintended permissive policies.
- **Recommended next steps:** Move table creation into a migration, verify
  bucket privacy and all effective policies in the live project, validate
  upload types/size, and atomically clean up the object when deleting a memory.

### Avatars and other image uploads

- **Frontend status:** Profile avatars are uploaded and displayed through
  `avatars` Storage paths and signed URLs. Chat and memories also upload media.
- **Backend status:** The inspected migrations create `chat-attachments` and
  `memories` buckets. No `avatars` bucket migration or avatar object policy
  was found. Actual bucket/policy state is **UNKNOWN**.
- **Integration status:** Avatar calls are present, but require externally
  provisioned bucket/policies if none exist.
- **Security status:** Signed URL usage is preferable to public URLs, but
  signed URL generation is only safe if the requester is authorized to read
  the object. Effective avatar policies are unknown.
- **Missing components:** Avatar bucket/policies, type/size rules, old-avatar
  cleanup, and privacy tests.
- **Recommended next steps:** Add an explicit private avatar bucket and
  user/partner read policy, then test cross-account access and object cleanup.

### Push notifications and important messages

- **Frontend status:** No push notification integration or important/pinned
  message workflow was found. The Android foreground service notification is
  specifically for active location sharing and is not a chat notification.
- **Backend status:** No push token table, notification trigger/RPC, or Edge
  Function was found. `supabase/functions/` has no function source in this
  repository.
- **Integration status:** Not implemented.
- **Security status:** Push authorization and device-token handling are not
  applicable until implemented. The current absence means messages do not
  have a repository-backed push delivery path.
- **Missing components:** Consent/settings, device token lifecycle, secure
  delivery worker/provider, notification authorization rules, important
  message schema/UI, and tests.
- **Recommended next steps:** Define push and message-priority requirements;
  implement a server-side delivery design without exposing provider secrets to
  Flutter; test opt-out and cross-couple isolation.

## 4. Supabase backend inventory

### Tables and relationships described in repository SQL

| Object | Defined columns/relationship in checked-in SQL | Source and status |
|---|---|---|
| `messages` | UUID ID; `couple_id -> couples`; `sender_id -> auth.users`; content/media fields; read/deleted flags; created timestamp. | Versioned migration exists. Presence in deployed DB **UNKNOWN**. |
| `user_presence` | UUID ID; unique `user_id -> auth.users`; nullable `pair_id -> couples`; status, session ID, and lifecycle timestamps. | Versioned migration exists. |
| `shared_locations` | `user_id` primary key to `auth.users`; `couple_id -> couples`; nullable coordinate pair with range check; update timestamp. | Versioned migration exists. |
| `couple_disconnect_approvals` | Composite primary key `(couple_id, user_id)`; both reference couples/auth users; request time. | Versioned migration exists. |
| `memories` | UUID ID; `couple_id -> couples`; `user_id -> auth.users`; image path/URL, caption, memory date, favorite flag, created time. | Docs setup SQL only; not a migration. |
| `couples`, `couple_members`, `profiles`, `pair_invites`, `pair_requests` | Referenced by app and SQL functions/policies, but no base `CREATE TABLE` for these was found in the reviewed migrations/docs. | Schema, keys, constraints, and deployed presence **UNKNOWN**. |

The migrations for messages, presence, locations and disconnect approvals
assume a pre-existing `public.couples` table; the RLS repair assumes
pre-existing `couple_members` and `profiles`. The repository does not show a
complete clean-database bootstrap sequence. The local Supabase config also
enables a seed file path, but no `supabase/seed.sql` was found.

### RLS and RPC inventory

- RLS is enabled in the reviewed migrations for `messages`, `user_presence`,
  `shared_locations`, and `couple_disconnect_approvals`. Disconnect approval
  table privileges are revoked from public/anon/authenticated; changes happen
  through security-definer RPCs.
- `messages` policies are couple scoped. A later migration revokes direct
  message update privileges and exposes the read-receipt RPC.
- `shared_locations` revokes direct writes and limits select to the active
  couple; start/update/stop RPCs derive user identity from `auth.uid()`.
- Pairing/profile policies and RPCs exist in manually-run docs SQL, but their
  effective live state cannot be verified. The helper functions and pairing
  RPCs are not part of the migration history in this repo.
- Presence policies limit direct row selection, but the security-definer
  summary RPC bypasses that protection unless its caller is authorized.
- No complete policy inventory is available. Additional policies on the live
  Supabase database can combine permissively with the shown policies; query
  `pg_policies` and Storage policies before claiming isolation.

### Realtime

- `messages`: added to `supabase_realtime` by a versioned migration.
- `shared_locations`: added to `supabase_realtime` by a versioned migration.
- `memories`: added in the docs setup SQL, not the migration chain.
- `user_presence`: no publication addition found, and Flutter does not
  subscribe to it.
- Typing status uses a Supabase Realtime broadcast channel in the chat client.
- Actual publication state in the deployed project is **UNKNOWN**.

### Storage

- `chat-attachments`: private bucket and couple-folder insert/select policies
  in a migration; no delete policy found.
- `memories`: docs setup plus migration define private bucket and
  couple-folder insert/select/delete policies. Effective deployed state is
  **UNKNOWN**.
- `avatars`: client referenced; no bucket/policy migration found.
- Bucket-level MIME/size configuration and all effective deployed policies:
  **UNKNOWN**.

### Edge Functions and Auth

- No Edge Function source exists under `supabase/functions/`. Enabling
  `[edge_runtime]` in the local config does not itself implement a function.
- Local Auth config enables signup, sets a six-character minimum password,
  disables email confirmations, and uses local development redirect URLs.
  The production Auth configuration and SMTP settings are **UNKNOWN**.
- Flutter has email/password Auth and password reset. No OAuth, MFA, or account
  deletion flow was found.
- Supabase is initialized from client configuration in
  `lib/core/supabase_config.dart`; key values are intentionally not repeated
  here. Client-side publishable keys are not server secrets. No service-role
  key reference was found in the inspected paths.

## 5. Integration and one-sided implementation summary

| Feature | Supabase calls from frontend | Backend source present | Overall result |
|---|---|---|---|
| Authentication | Supabase Auth signup/sign-in/reset/auth-state stream | Local Auth config only; hosted settings unknown | Connected; live settings and callback behavior unknown. |
| Pairing | Multiple pairing RPCs and direct reads | Functions/policies in docs; core tables absent from migrations | Intended integration, not reproducible from migrations; deployed state unknown. |
| Chat/read receipts | `messages`, `mark_messages_as_read`, attachment Storage, Realtime | Message and attachment migrations | Connected by source; requires baseline `couples` and applied migrations. |
| Presence | None found | Presence table/RPC migration | Backend-only; arbitrary presence lookup risk. |
| Live location | Shared-location stream and start/update/stop RPCs | Location migration, RLS and Realtime | Both sides present; deployed/device behavior unverified. |
| Diary/notes | None; `SharedPreferences` only | None | Frontend local-only, not a shared diary. |
| Memories | Table CRUD, upload and signed URLs, Realtime | Docs schema plus private-storage migration | Both sides described, but base table is not in migration chain. |
| Avatars | Storage upload and signed URL reads | No avatar storage setup found | Frontend dependency on an unknown/manual bucket. |
| Push notifications | None found | No Edge Function/token infrastructure found | Not implemented on either side. |
| Important messages | No priority field/workflow found | No schema/policy found | Not implemented on either side. |

## 6. Findings requiring attention

### High — Presence summary can disclose arbitrary users' presence

`partner_presence_summary(p_partner_id)` is `SECURITY DEFINER`, selects by the
caller-supplied ID, and does not validate authentication or active-pair
membership. The migration also does not explicitly revoke public function
execution. If deployed with default PostgreSQL function privileges, the helper
can bypass table RLS and disclose online/last-seen state for arbitrary users.
Check actual grants immediately and restrict this RPC to the caller's verified
partner.

### High — RLS test does not establish an authenticated RLS context

The test sets `request.jwt.claims`, but never executes `SET LOCAL ROLE
authenticated`. If run as the usual SQL editor/database owner, table-owner or
superuser RLS bypass can invalidate the select assertions. In addition, the
third-member test deliberately raises a “test failed” exception if insertion
succeeds, then catches `WHEN OTHERS`; the handler can catch that same
sentinel and only emit a NOTICE. The test can therefore report success without
proving the limit. No run result was available.

### High — Pairing concurrency and one-active-pair invariant are not proven

The documented max-member trigger counts members without locking a couple row
or using a serialized constraint. `approve_pair_request` checks whether each
user is already paired before inserting, without locking those users/request
rows. Concurrent approvals can race unless the missing base schema has
additional unique constraints or transaction serialization. Those constraints
are **UNKNOWN**.

### High — Migrations alone cannot bootstrap the documented application

The versioned SQL assumes baseline `couples` and related tables that are not
created by the migration set. Pairing tables/RPCs and the memories table are
only in SQL documents. Consequently, a clean Supabase database cannot be
reproducibly built from the checked-in migration chain alone based on inspected
files; whether the live DB was manually initialized is **UNKNOWN**.

### Medium — Pairing schema documents disagree

`complete_pairing_and_rls_fix.sql` uses `owner_id`/`requester_id` for
`pair_requests`; `fix_rls_infinite_recursion.sql` uses `sender_id`/`receiver_id`.
The Flutter direct-query fallback expects a `sender` foreign-key relationship
named `pair_requests_sender_id_fkey`. These contracts do not match in the
reviewed sources and can make a fallback or SQL setup fail, depending on which
schema is deployed.

### Medium — Invite codes have limited entropy and no RPC throttling shown

The pairing SQL creates a six-character hexadecimal code from `MD5(RANDOM()...)`
with a 10-minute expiry. No request-level attempt limit or cooldown is shown.
Auth email limits do not throttle this RPC. A deployed edge/API-level
throttle or stronger code generator may exist, but that is **UNKNOWN**.

### Medium — Storage cleanup and avatar setup are incomplete in repo

Chat message delete does not remove its attachment, and the chat storage
policies do not permit object deletion. Memories deletion removes the metadata
row but the inspected client does not remove the corresponding Storage object.
Avatar upload also assumes an `avatars` bucket whose setup/policies are absent
from the reviewed SQL. This can leave orphaned files or fail at runtime;
effective live Storage state is **UNKNOWN**.

### Low — Claims exceed implementation and validation coverage

README scope mentions online/offline presence, push notifications, and a shared
diary, but the repository currently has no presence client, push delivery
pipeline, or server-backed diary. There is no Supabase integration test for
two paired users, a third unrelated user, Storage access, offline/reconnect, or
concurrent pairing.

## 7. Prioritized backend tasks

1. **P0 — Verify and contain presence exposure.** Inspect deployed function
   grants and replace/restrict `partner_presence_summary` so only an
   authenticated caller's actual partner can be queried; explicitly revoke
   default execution from `PUBLIC`/`anon`.
2. **P0 — Establish the canonical baseline and migration path.** Add or
   reconcile migrations for `profiles`, `couples`, `couple_members`,
   `pair_invites`, and `pair_requests`; include memories table setup and
   required constraints. Confirm a fresh local reset/build succeeds without
   manual SQL.
3. **P0 — Make pairing integrity concurrency-safe.** Enforce one active
   couple per user and at most two members through database constraints and
   serialized/atomic RPCs; add rate limiting and secure invite-code generation.
4. **P1 — Replace the ineffective RLS SQL test.** Run as a non-owner
   `authenticated` role with correctly provisioned test identities, fail
   closed on unexpected success, and cover cross-couple messages, memories,
   locations, storage objects, invite brute-force, and concurrent approvals.
5. **P1 — Reconcile pairing SQL contracts.** Choose one request schema and
   update the setup SQL, RLS repair SQL, foreign-key relationship names, and
   Flutter fallback queries to match.
6. **P1 — Audit effective production RLS and Storage policies.** Compare live
   `pg_policies`, grants, bucket privacy and object policies against source;
   verify no leftover permissive policy exposes pair data or media.
7. **P1 — Complete storage lifecycle.** Create the private avatar bucket and
   policies; add safe deletion/cleanup for message and memory media; enforce
   allowed MIME types and size limits.
8. **P2 — Implement product backend gaps if still required.** Add a shared,
   couple-scoped diary; presence client + authorized heartbeat/realtime
   behavior; push token and delivery flow; important-message schema and
   authorization.
9. **P2 — Define operational safeguards.** Add stale presence/location
   retention, Auth redirect/confirmation policy, deployed migration checks,
   and two-account/offline/reconnect integration tests.

## Final status

Frontend screens and direct Supabase integration exist for authentication,
pairing, chat, location, memories, and avatars. Notes remain local-only.
Presence is backend-only; push notifications and important messages are absent.
The backend has useful security migrations for chat and location, but the
versioned migration set is not a complete database bootstrap, and deployment
state is **UNKNOWN**. Prioritize deployed-schema verification, presence RPC
authorization, safe pairing integrity, and a valid RLS test before treating
the app's privacy guarantees as verified.
