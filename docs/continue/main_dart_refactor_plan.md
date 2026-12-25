# Together `lib/main.dart` Refactor Plan

> **Phase:** G — Monolith extraction and modularization  
> **Scope:** Planning/documentation only. No source refactors in this phase.  
> **Target artifact:** `docs/continue/main_dart_refactor_plan.md`  
> **Primary input inspected:** `lib/main.dart` (2049 lines), `lib/` tree, `lib/core/*`, existing screens/services, `AGENTS.md`

---

## 1. Executive Summary

`lib/main.dart` is a **2049-line monolith** containing app bootstrap, top-level app shell, auth gate, auth UI/logic, home shell/navigation, profile management, pairing disconnect UX, in-app notifications UI/realtime subscription, placeholder routing, and legacy commented pairing scaffolding.

The file mixes:
- **Bootstrap concerns** (Supabase init, foreground task init, theme controller creation, app entrypoint)
- **Cross-cutting concerns** (auth error mapping, Supabase client singleton usage)
- **Feature UI + business logic** (Auth, Home/Profile, Notifications, Disconnect, navigation to Pairing/Chat/Memories/Location/Notes/Diary)
- **Dead/commented code** (inline `PairingScreen` stub at EOF)

### Extraction target
Reduce `main.dart` to a thin **application shell** (~150–300 LOC target) that owns only:
- process/bootstrap initialization (`main`, Supabase init, LocationSharingService init hook)
- root widget composition (`TogetherApp`)
- top-level routing/auth gating
- global theme/locale wiring

All feature UI, feature services/repositories, and feature state move into `lib/features/*` and/or reusable `lib/core/*` modules with clear boundaries.

### Classification key (used throughout)
| Code | Meaning | Refactor impact |
|---|---|---|
| **B** | Bootstrap / app wiring | Keep in shell or `core/app_bootstrap` |
| **C** | Cross-cutting/core primitive | Move to `core/*` if reusable |
| **F-Auth** | Authentication feature | Extract to `features/auth/*` |
| **F-Home** | Home shell/dashboard/profile hub | Extract to `features/home/*` |
| **F-Pair** | Pairing/connect flow | Extract to `features/pairing/*` |
| **F-Notif** | In-app notifications | Extract to `features/notifications/*` |
| **F-Disc** | Pair disconnect flow | Extract to `features/disconnect/*` |
| **F-Chat/Mem/Lok/Notes/Diary** | Feature screens/services | Extract to respective `features/*` |
| **D** | Dead/commented/legacy | Remove after extraction verification |

---

## 2. Current Architecture Analysis

### 2.1 File and module inventory (current)
- `lib/main.dart` — **2049 LOC**, monolith (**B/C/F-mixed/D**)
- Flat feature screens in `lib/`: `welcome_screen.dart`, `pairing_screen.dart`, `chat_screen.dart`, `memories_screen.dart`, `location_screen.dart`, `notes_screen.dart` (**F-mixed**, partially extracted already)
- `lib/location_sharing_service.dart` — location foreground/service logic (**F-Lok service candidate**, currently flat)
- `lib/shared/widgets/together_components.dart` — shared UI components (**C**)
- `lib/core/supabase_config.dart` — Supabase URL/key config (**C/B**)
- `lib/core/theme/*` — theme tokens/controller/app theme (**C**, already extracted)
- `lib/core/widgets/*` — glass UI primitives (**C**, already extracted)
- `lib/core/responsive_layout.dart`, `lib/core/localization.dart` — layout/i18n helpers (**C**, already extracted)
- `lib/main.dart.backup` — historical backup artifact (**D**, non-runtime)

### 2.2 Functional areas inside `main.dart`

| Area | Approx. location | Classification | Contents | Notes / extraction readiness |
|---|---:|---|---|---|
| Imports & global alias | 1–53 | B/C | Flutter/Supabase imports, `supabase` getter, `const purple` alias to `TogetherColors.primary` | `purple` alias is legacy convenience; keep compatibility shim during migration |
| Auth error mapping | 22–52 | F-Auth/C | `authErrorMessage(Object error)` maps Supabase/Auth exceptions to UX strings | Pure-ish helper; easy extraction |
| Bootstrap & entrypoint | 54–66 | B | `main()` initializes binding, location service, theme controller, Supabase (`SupabaseConfig`), runs `TogetherApp` | Must preserve init order and singleton behavior |
| Root app & theme wiring | 68–108 | B | `TogetherApp`/`_TogetherAppState`, `AnimatedBuilder` on `themeController`, `MaterialApp` theme/locale config | Keep in shell; can move router builder later |
| Auth gate / session routing | 110–146 | F-Auth/B | `AuthGate` listens to `onAuthStateChange`, routes to `WelcomeScreen` or `HomeScreen` | Critical flow; must preserve redirect behavior and `together://login-callback` compatibility |
| Auth screen (login/register/reset) | 148–437 | F-Auth | `AuthScreen` + state: form validation (email regex, 6-char password, confirm match), sign in/up, password reset, resend verification, locale toggle, UI states/loading | Largest cohesive auth block; high-value extraction |
| Home shell, nav, dashboard, profile, notifications, disconnect | 439–1673 | F-Home + F-Notif + F-Disc (+ nav glue) | `HomeScreen` + state: tab state/index history, profile load/edit/avatar, pairing status loading, notifications fetch/realtime/read/overlay, disconnect RPC flow, feature cards/navigation to Chat/Memories/Location/Notes/Diary/Pairing/Profile, custom bottom nav, back handling | Primary monolith hotspot; should be decomposed by feature seams |
| Legacy inline pairing stub (commented) | 1675–2049 (esp. 2031–2049) | D | Commented `PairingScreen` placeholder and note that pairing moved to `lib/pairing_screen.dart` | Remove after confirming no references |
| Profile screen (secondary) | 1676–2030 | F-Home (profile subfeature) | `ProfileScreen` + avatar pick/upload/profile save in same file | Overlaps with `HomeScreen.editProfile()`/`loadProfile()`; consolidate during extraction |

### 2.3 Architectural observations
- **State management:** Local `setState` + controller/listener (`ThemeController`) only; no centralized app/feature state container.
- **Supabase access:** Direct `Supabase.instance.client` via global getter and inline queries/RPCs in widgets (`Auth`, `Home`, `Notifications`, `Disconnect`, profile/pairing checks).
- **Navigation:** Imperative `Navigator.push`/`MaterialPageRoute` from `HomeScreen`; `AuthGate` acts as auth router. No named route table / no `go_router`.
- **Auth callback:** Deep-link callback `together://login-callback` is configured externally (Supabase/project config) and relied upon by auth flows; code must preserve compatibility.
- **Localization:** Uzbek default (`Locale('uz')`), supported `uz/en`; auth screen includes language toggle and `context.tr(...)` usage.
- **Realtime:** Notifications subscription is managed directly in `HomeScreen` state.
- **Partial modularization exists:** `core/` and some flat screens are already extracted, but feature logic/services remain coupled to `main.dart` and direct Supabase calls.
- **Risk concentration:** Auth flow, pairing/connect status, and Supabase bootstrap/init order are all in one file—small refactors can regress login/session routing.

### 2.4 Dependency hotspots to preserve
- `Supabase.initialize(...)` must complete before widgets read `Supabase.instance.client`.
- `LocationSharingService.initialize()` runs in `main()` before app start (side-effectful; verify idempotency/platform guards during extraction).
- `AuthGate` stream subscription to auth state is the session source-of-truth for routing.
- `HomeScreen` assumes valid session/user and pair/profile data presence; null/empty states must remain defensive.
- RPC/table contracts used in `main.dart`: `profiles`, `pairs`, `notifications`, `get_pair_disconnect_status`, `request_pair_disconnect`, `cancel_pair_disconnect_request`, `decline_pair_disconnect_request` (treat as backend contract dependencies; do not change).

---

## 3. Target Architecture

### 3.1 Target module layout

```text
lib/
  main.dart                         # thin shell: bootstrap + runApp
  core/
    app/
      app.dart                      # TogetherApp (MaterialApp/theme/locale)
      app_bootstrap.dart            # init order: binding, services, supabase, theme
      app_router.dart               # (Wave 7 option) route table / route helpers
    config/
      supabase_config.dart          # existing (or moved alias from core/supabase_config.dart)
    theme/                          # existing
    widgets/                        # existing glass widgets
    responsive_layout.dart          # existing
    localization.dart               # existing
    supabase/
      supabase_client_provider.dart # optional: typed access/wrapper (no behavior change)

  shared/
    widgets/
      together_components.dart      # existing shared components

  features/
    auth/
      presentation/
        auth_gate.dart
        auth_screen.dart
        welcome_screen.dart         # moved from lib/welcome_screen.dart
        widgets/
      application/
        auth_controller.dart        # optional incremental extraction
      domain/
        auth_error_mapper.dart
      data/
        auth_repository.dart        # Supabase auth calls wrapper

    home/
      presentation/
        home_screen.dart            # shell/dashboard/profile hub
        home_page.dart              # optional split from large screen
        profile_page.dart           # optional split
        widgets/
          home_bottom_nav.dart
          feature_card.dart
      application/
        home_controller.dart        # optional
      data/
        profile_repository.dart

    pairing/
      presentation/
        pairing_screen.dart         # moved from lib/pairing_screen.dart
      data/
        pairing_service.dart        # pair/member/profile pairing queries

    chat/
      presentation/
        chat_screen.dart            # moved from lib/chat_screen.dart
      data/
        chat_service.dart
        chat_realtime_subscription.dart

    memories/
      presentation/
        memories_screen.dart        # moved from lib/memories_screen.dart
      data/
        memories_service.dart

    location/
      presentation/
        location_screen.dart        # moved from lib/location_screen.dart
      data/
        location_sharing_service.dart # moved from lib/location_sharing_service.dart
        location_repository.dart      # Supabase location reads/writes (if present/needed)

    notes/
      presentation/
        notes_screen.dart           # moved from lib/notes_screen.dart
      data/
        notes_local_store.dart      # SharedPreferences/local-only boundary

    diary/
      presentation/
        shared_diary_entries_screen.dart # extracted/moved if currently in main/other
      data/
        diary_repository.dart

    disconnect/
      presentation/
        pair_disconnect_sheet.dart / dialog.dart
      data/
        disconnect_repository.dart  # RPC wrappers (status/request/cancel/decline)

    notifications/
      presentation/
        notifications_sheet.dart / notifications_view.dart
      application/
        notifications_controller.dart # optional incremental
      data/
        notifications_repository.dart
        notifications_realtime_source.dart
```

### 3.2 Mapping: current -> target (planned)

| Current | Target | Classification | Notes |
|---|---|---|---|
| `lib/main.dart` (`main`, `TogetherApp`, bootstrap) | `lib/main.dart` + `lib/core/app/app_bootstrap.dart` + `lib/core/app/app.dart` | B | Keep `main.dart` minimal; preserve init order |
| `authErrorMessage()` | `lib/features/auth/domain/auth_error_mapper.dart` | F-Auth/C | Pure function; reusable in auth UI |
| `AuthGate` | `lib/features/auth/presentation/auth_gate.dart` | F-Auth/B | Session routing boundary |
| `AuthScreen` + `_AuthScreenState` | `lib/features/auth/presentation/auth_screen.dart` (+ optional widgets/controller) | F-Auth | Preserve validation and reset/resend flows |
| `lib/welcome_screen.dart` | `lib/features/auth/presentation/welcome_screen.dart` | F-Auth | Move after auth imports stabilized |
| `HomeScreen` (shell/nav/dashboard/profile glue) | `lib/features/home/presentation/home_screen.dart` (+ splits) | F-Home | Largest extraction; split by UI sections incrementally |
| Notifications UI/state/realtime in `HomeScreen` | `lib/features/notifications/*` | F-Notif | Extract repository/realtime first, UI second |
| Disconnect dialog/RPC flow in `HomeScreen` | `lib/features/disconnect/*` | F-Disc | Isolate RPC calls and side effects (e.g. stop location sharing) |
| Profile load/edit/avatar logic in `HomeScreen` / `ProfileScreen` | `lib/features/home/*` (profile subfeature) + data repo | F-Home | Consolidate duplicated profile logic |
| `lib/pairing_screen.dart` | `lib/features/pairing/presentation/pairing_screen.dart` | F-Pair | Add `pairing_service.dart` for Supabase access |
| `lib/chat_screen.dart` | `lib/features/chat/presentation/chat_screen.dart` | F-Chat | Realtime/subscription boundary extraction in Wave 4 |
| `lib/memories_screen.dart` | `lib/features/memories/presentation/memories_screen.dart` | F-Mem | Service/repo extraction as needed |
| `lib/location_screen.dart` | `lib/features/location/presentation/location_screen.dart` | F-Loc | Keep permission/consent UX intact |
| `lib/location_sharing_service.dart` | `lib/features/location/data/location_sharing_service.dart` | F-Loc | Preserve foreground task behavior/init contract |
| `lib/notes_screen.dart` | `lib/features/notes/presentation/notes_screen.dart` | F-Notes | Local-only (SharedPreferences) boundary |
| Shared diary entries UI (if present/integrated) | `lib/features/diary/presentation/shared_diary_entries_screen.dart` | F-Diary | Locate actual source before move; may be in existing screen/file not fully inspected |
| App notifications screen/view (beyond sheet in home) | `lib/features/notifications/presentation/*` | F-Notif | If a dedicated screen exists, move it; otherwise formalize sheet/view module |
| `lib/core/supabase_config.dart`, theme/widgets/localization/responsive | keep in `lib/core/*` (optionally reorganize config path aliases) | C | Minimize churn; prefer compatibility exports if paths change |
| `lib/shared/widgets/together_components.dart` | keep or migrate gradually to `core/widgets` / `shared/widgets` | C | Avoid duplicate design systems |

### 3.3 Architectural principles for extraction
- **Behavior-preserving first:** move code with minimal logic changes; refactor internals after compile/analyze parity.
- **Single Supabase client path:** preserve `Supabase.instance.client` singleton semantics (wrapper allowed, no second initialization).
- **Feature boundaries over layer purity:** prioritize safe extraction seams (Auth, Pairing, Notifications, Disconnect) before deep MVVM rewrites.
- **Localization/auth callback invariants:** no route/deeplink/auth-flow behavior changes during extraction waves.
- **No security regressions:** do not alter RLS assumptions, RPC usage semantics, or pair scoping in client logic without explicit backend review.

---

## 4. Extraction Waves (Dependency-Ordered)

> Each wave should be a small, reviewable PR/commit set with `flutter analyze` green before merge. No wave may claim feature completion if auth/navigation/regression checks are skipped.

### Wave 1 — Core infra and shell scaffolding (low-risk prep)
**Goal:** Stabilize bootstrap boundaries and create target folders/import conventions without changing runtime behavior.

- **Scope (C/B):** `main.dart` bootstrap sections, optional `core/app/*` scaffolding, compatibility exports.
- **Files to create (planned):**
  - `lib/core/app/app_bootstrap.dart`
  - `lib/core/app/app.dart` (optional in Wave 1; can defer to Wave 7)
  - `lib/features/*` directory skeletons (created as files are moved)
- **Files to modify (planned):**
  - `lib/main.dart` (extract bootstrap helpers / imports cleanup only)
  - `lib/core/supabase_config.dart` (only if path aliasing needed; otherwise unchanged)
- **Extraction steps:**
  1. Identify and isolate bootstrap sequence in `main()` (binding, `LocationSharingService.initialize()`, theme controller init, `Supabase.initialize`, `runApp`).
  2. Move bootstrap logic into `app_bootstrap.dart` behind a single `bootstrap()`/`initializeApp()` function.
  3. Keep `Supabase.instance.client` access pattern unchanged; avoid introducing alternate clients.
  4. Preserve `TogetherColors.primary`/`purple` usage (temporary compatibility constant if needed).
- **Rollback plan:** Revert `main.dart` bootstrap extraction commit; restore inline `main()` body.
- **Verification:**
  - `flutter analyze`
  - App launch smoke test (manual): splash/start reaches `AuthGate` without init exceptions

### Wave 2 — Auth feature extraction
**Goal:** Move auth gate, auth screen, welcome screen, and auth helpers out of `main.dart` while preserving auth/session behavior exactly.

- **Scope (F-Auth/B):** `authErrorMessage`, `AuthGate`, `AuthScreen`, welcome flow integration.
- **Files to create (planned):**
  - `lib/features/auth/domain/auth_error_mapper.dart`
  - `lib/features/auth/presentation/auth_gate.dart`
  - `lib/features/auth/presentation/auth_screen.dart`
  - `lib/features/auth/data/auth_repository.dart` (optional first pass; can wrap existing calls)
  - `lib/features/auth/presentation/welcome_screen.dart` (moved target)
- **Files to modify (planned):**
  - `lib/main.dart` (remove auth classes/helpers; import new auth entrypoints)
  - `lib/welcome_screen.dart` (move/replace with export or update imports)
  - Any files importing moved auth widgets (if applicable)
- **Extraction steps:**
  1. Extract `authErrorMessage()` as-is to `auth_error_mapper.dart`.
  2. Move `AuthGate` to `features/auth/presentation/auth_gate.dart` with unchanged `onAuthStateChange` routing logic.
  3. Move `AuthScreen` and state to `features/auth/presentation/auth_screen.dart`; preserve validation rules, reset password flow, resend verification flow, loading/error states, and locale toggle.
  4. Move/alias `welcome_screen.dart` into feature path; update imports.
  5. Confirm `together://login-callback` handling remains intact (Supabase config/deep-link path unchanged).
- **Rollback plan:** Revert auth extraction commits; restore auth classes/functions to `main.dart` and original welcome import path.
- **Verification:**
  - `flutter analyze`
  - Manual auth smoke: launch -> welcome/auth gate, sign-in, sign-up validation, password reset action, session redirect to home
  - Confirm locale toggle still works on auth screen

### Wave 3 — Pairing feature extraction
**Goal:** Move pairing UI out of flat `lib/` into feature module and isolate pairing data/service logic used by home/auth-adjacent flows.

- **Scope (F-Pair):** `pairing_screen.dart`, pairing status/member/profile lookups currently embedded in `HomeScreen`.
- **Files to create (planned):**
  - `lib/features/pairing/presentation/pairing_screen.dart` (moved target)
  - `lib/features/pairing/data/pairing_service.dart`
  - `lib/features/pairing/domain/pairing_models.dart` (optional)
- **Files to modify (planned):**
  - `lib/pairing_screen.dart` (move/replace/export)
  - `lib/features/home/presentation/home_screen.dart` (after Wave 4/5 prep) or `lib/main.dart` temporarily
  - Any navigation call sites to `PairingScreen`
- **Extraction steps:**
  1. Move `pairing_screen.dart` into `features/pairing/presentation/` with minimal edits.
  2. Introduce `pairing_service.dart` wrapping existing Supabase queries/RPC-adjacent pairing lookups (no contract changes).
  3. Replace direct pairing status/member lookups in `HomeScreen` with service calls (same query semantics).
  4. Delete commented legacy pairing stub from `main.dart` once references are clean.
- **Rollback plan:** Restore flat `lib/pairing_screen.dart` and inline lookups in `HomeScreen`; revert service introduction.
- **Verification:**
  - `flutter analyze`
  - Manual: navigate to pairing screen, existing pair detection, partner name/avatar resolution, unpaired state UI

### Wave 4 — Chat feature extraction
**Goal:** Move chat screen and isolate chat data/realtime logic to reduce home/navigation coupling and prepare realtime ownership boundaries.

- **Scope (F-Chat):** `chat_screen.dart`, chat navigation glue from home; realtime/chat subscriptions if present.
- **Files to create (planned):**
  - `lib/features/chat/presentation/chat_screen.dart` (moved target)
  - `lib/features/chat/data/chat_service.dart`
  - `lib/features/chat/data/chat_realtime_subscription.dart` (if needed)
- **Files to modify (planned):**
  - `lib/chat_screen.dart` (move/replace/export)
  - Home navigation call sites (`main.dart` initially, later `features/home/...`)
- **Extraction steps:**
  1. Move chat screen into feature folder and update imports/routes/navigation targets.
  2. Extract Supabase chat queries/mutations/realtime listeners into `chat_service`/subscription helper with unchanged payload handling.
  3. Verify pair-scoped assumptions remain intact in client-side queries (no behavior change).
- **Rollback plan:** Restore flat `lib/chat_screen.dart` and inline chat data access.
- **Verification:**
  - `flutter analyze`
  - Manual: open chat from home, load messages, send/receive path smoke (with realtime enabled in environment)

### Wave 5 — Memories, Location, and Diary feature extraction
**Goal:** Extract remaining core relationship features with special care for location consent/sharing side effects and diary screen ownership.

- **Scope (F-Mem, F-Loc, F-Diary):** `memories_screen.dart`, `location_screen.dart`, `location_sharing_service.dart`, diary screen/module (locate actual implementation).
- **Files to create (planned):**
  - `lib/features/memories/presentation/memories_screen.dart` (moved)
  - `lib/features/memories/data/memories_service.dart`
  - `lib/features/location/presentation/location_screen.dart` (moved)
  - `lib/features/location/data/location_sharing_service.dart` (moved)
  - `lib/features/location/data/location_repository.dart` (if needed)
  - `lib/features/diary/presentation/shared_diary_entries_screen.dart` (moved/extracted)
  - `lib/features/diary/data/diary_repository.dart`
- **Files to modify (planned):**
  - `lib/memories_screen.dart`, `lib/location_screen.dart`, `lib/location_sharing_service.dart` (moves/exports)
  - `lib/main.dart` bootstrap import/call site for `LocationSharingService.initialize()`
  - Home navigation and feature wiring
- **Extraction steps:**
  1. Move memories/location screens into feature folders with import updates only.
  2. Move `location_sharing_service.dart` and preserve initialization/lifecycle API (`initialize`, `stop`, foreground task behavior) exactly.
  3. Update bootstrap and disconnect flow call sites to new service location without changing invocation semantics.
  4. Locate and extract diary UI/data access (shared diary entries) into `features/diary/*`; if currently embedded elsewhere, isolate screen first then data access.
  5. Re-verify consent boundaries in UI/service wiring (no hidden tracking, no auto-start regressions).
- **Rollback plan:** Revert file moves and restore original import paths/service location; keep bootstrap call sequence unchanged.
- **Verification:**
  - `flutter analyze`
  - Manual: memories screen opens/loads; location screen opens; location sharing start/stop still functions per existing consent flow; diary screen navigation/rendering works

### Wave 6 — Notifications and Disconnect feature extraction
**Goal:** Remove high-churn home-coupled logic for notifications and pair disconnect into dedicated feature modules.

- **Scope (F-Notif, F-Disc):** notification fetch/realtime/read/UI in `HomeScreen`, disconnect status/request/cancel/decline flow and side effects.
- **Files to create (planned):**
  - `lib/features/notifications/data/notifications_repository.dart`
  - `lib/features/notifications/data/notifications_realtime_source.dart`
  - `lib/features/notifications/presentation/notifications_sheet.dart` (or view/widget extracted from home)
  - `lib/features/notifications/presentation/app_notifications_screen.dart` (if a dedicated screen is required/exists)
  - `lib/features/disconnect/data/disconnect_repository.dart`
  - `lib/features/disconnect/presentation/pair_disconnect_flow.dart` (dialog/sheet/controller helper)
- **Files to modify (planned):**
  - `lib/features/home/presentation/home_screen.dart` (or temporary `lib/main.dart` owner until fully extracted)
  - `lib/features/location/data/location_sharing_service.dart` call sites (stop on disconnect) — behavior-preserving only
- **Extraction steps:**
  1. Extract notification queries (`notifications` table), local state transforms, and realtime channel setup/teardown into repository/realtime source.
  2. Extract notifications UI (sheet/list/read actions) into presentation module; keep unread badge logic parity.
  3. Extract disconnect RPC calls and confirmation/dialog flow into `disconnect` feature; preserve exact RPC names and branching (`request/cancel/decline/status`).
  4. Preserve side effect: stop location sharing when disconnect completes successfully (same condition as today).
- **Rollback plan:** Re-inline notification/disconnect logic into home state class; remove extracted modules.
- **Verification:**
  - `flutter analyze`
  - Manual: notification badge/count, open notifications panel, mark read, realtime insert updates; disconnect status/request/cancel/decline flows; location sharing stops on successful disconnect

### Wave 7 — `main.dart` shell finalization (router/theme/bootstrap cleanup)
**Goal:** Leave `main.dart` as a thin composition root and finalize navigation/bootstrap structure.

- **Scope (B/C):** residual routing/nav helpers, app widget composition, import cleanup, dead code removal.
- **Files to create (planned):**
  - `lib/core/app/app_router.dart` (optional; only if named routes are introduced safely)
  - `lib/features/home/presentation/home_screen.dart` final location (if not completed earlier)
  - `lib/features/notes/presentation/notes_screen.dart` and `notes_local_store.dart` (if deferred)
- **Files to modify (planned):**
  - `lib/main.dart` (final shell)
  - Feature screens moved earlier (import/path normalization)
- **Extraction steps:**
  1. Ensure `HomeScreen`, `ProfileScreen` consolidation, and any remaining feature pages are fully removed from `main.dart`.
  2. Centralize app-level widget composition in `core/app/app.dart` (or equivalent) and keep `main.dart` focused on bootstrap + `runApp`.
  3. Decide and apply navigation strategy incrementally (keep imperative navigation or introduce route table) without breaking `AuthGate` and auth callback behavior.
  4. Remove dead/commented code and stale backups references (do not delete `main.dart.backup` unless explicitly approved).
- **Rollback plan:** Revert final shell split; keep prior extracted feature modules but restore previous `main.dart` composition.
- **Verification:**
  - `flutter analyze`
  - Full manual smoke regression (auth, pairing, chat, memories, location, notes, diary, notifications, disconnect)
  - Hot reload/restart sanity after navigation/theme changes

---

## 5. Per-Wave Execution Detail (Files, Steps, Rollback, Verification)

| Wave | Primary files to create | Primary files to modify/move | Key extraction steps | Rollback plan | Verification (minimum) |
|---|---|---|---|---|---|
| 1. Core infra | `core/app/app_bootstrap.dart` (+ optional `core/app/app.dart`) | `main.dart` | Isolate init sequence; preserve Supabase/theme/location init order; no behavior changes | Revert bootstrap commit; inline init in `main.dart` | `flutter analyze`; launch smoke to `AuthGate` |
| 2. Auth | `features/auth/domain/auth_error_mapper.dart`, `features/auth/presentation/auth_gate.dart`, `features/auth/presentation/auth_screen.dart`, (optional repo/controller) | `main.dart`, move `welcome_screen.dart` | Extract error mapper, gate, auth screen with validation/reset/resend intact; preserve callback flow | Restore auth classes/helpers to `main.dart` | `flutter analyze`; sign-in/up/reset/resend/session redirect; locale toggle |
| 3. Pairing | `features/pairing/presentation/pairing_screen.dart`, `features/pairing/data/pairing_service.dart` | `pairing_screen.dart` (move), home/main call sites | Move screen; wrap pairing lookups; remove commented legacy stub | Restore flat screen and inline lookups | `flutter analyze`; pairing navigation/status/partner resolution |
| 4. Chat | `features/chat/presentation/chat_screen.dart`, `features/chat/data/chat_service.dart`, optional realtime helper | `chat_screen.dart` (move), nav call sites | Move UI; isolate queries/realtime with same contracts | Restore flat screen and inline data access | `flutter analyze`; chat open/load/send-receive smoke |
| 5. Memories + Location + Diary | feature presentation/data modules for memories/location/diary; moved `location_sharing_service.dart` | `memories_screen.dart`, `location_screen.dart`, `location_sharing_service.dart`, bootstrap/home call sites, diary source file(s) | Move screens/services; preserve location init/stop API and consent behavior; extract diary boundaries | Revert moves and import path changes | `flutter analyze`; feature navigation; location start/stop consent flow; diary render/load |
| 6. Notifications + Disconnect | `features/notifications/{data,presentation}/*`, `features/disconnect/{data,presentation}/*` | home screen state/UI (or temp `main.dart`) | Extract notifications repo/realtime/UI and disconnect RPC flow; preserve side effects | Re-inline logic into home | `flutter analyze`; badge/realtime/read flows; disconnect request/cancel/decline/status |
| 7. Main shell | optional `core/app/app_router.dart`, final feature path normalization | `main.dart`, remaining feature moves/import cleanup | Finalize thin shell, consolidate profile/home remnants, remove dead code, optional routing refactor | Revert shell finalization commit | `flutter analyze`; hot reload/restart; end-to-end smoke across core flows |

**Execution rule for every wave:** one concern at a time, compile/analyze after each extraction step, and no backend contract/RPC/table-name changes in this refactor initiative unless separately planned and approved.

---

## 6. State Management Decision

### Decision (Phase G): **Keep current lightweight state approach; defer framework migration**

- **Theme/global UI state:** Keep `ThemeController` pattern (`ChangeNotifier`/controller + app-level rebuild) in `core/theme` and root shell wiring.
- **Feature state (initial extraction waves):** Keep `StatefulWidget` + `setState` and existing controller patterns while moving code into feature modules.
- **Service/data access:** Introduce thin feature repositories/services (plain Dart classes) as extraction seams, but do **not** couple extraction to a state-management migration.

### Rationale
- `main.dart` refactor risk is primarily **structural coupling**, not lack of a state library.
- Introducing Provider/Riverpod/Bloc during extraction increases diff size and regression surface (lifecycle, rebuild semantics, async state handling).
- A behavior-preserving move-first strategy enables safer verification of auth, realtime subscriptions, and RPC flows.

### Guardrails during extraction
- No global mutable singletons for feature state beyond existing Supabase/theme primitives.
- Realtime subscriptions must have explicit lifecycle ownership (`subscribe`/`unsubscribe`/`dispose`) in the owning widget/controller/service.
- Avoid duplicating source-of-truth (e.g., notifications list + unread count) across modules without a single owner.
- Keep side effects (e.g., `LocationSharingService.stop` on disconnect) in clearly named application/data orchestration methods.

### Future (post-refactor, separate ADR/phase)
- Re-evaluate **Provider** or **Riverpod** for feature-level state once modules are extracted and test seams exist.
- Prioritize candidates with async + realtime complexity: **Notifications**, **Chat**, **Pairing/Connection status**, **Location sharing state**.
- Migration should be incremental per feature (not big-bang) with tests and no UX behavior changes.

---

## 7. Navigation Strategy

### Current state (baseline)
- **Auth routing:** `AuthGate` (`StreamBuilder<AuthState>` on `Supabase.instance.client.auth.onAuthStateChange`) chooses `WelcomeScreen` vs `HomeScreen`.
- **In-app navigation:** Imperative `Navigator.push(MaterialPageRoute(...))` from `HomeScreen`/feature screens.
- **Internal home sections:** Bottom-nav/tab index state inside `HomeScreen` (`_selectTab`, `_handleBack`, custom nav UI).
- **Auth callback/deep link dependency:** `together://login-callback` must remain valid for Supabase auth flows (email verification/reset/magic-link flows as configured).

### Decision (Phase G): **Preserve imperative navigation; defer go_router migration**

- Keep `AuthGate` as the top-level session gate during all extraction waves.
- Keep imperative `Navigator.push/pop` and existing tab state behavior while files are moved.
- Do **not** introduce `go_router`/named-route rewrites in the same PRs as feature extraction unless required for compile correctness.
- Optional in Wave 7: add `core/app/app_router.dart` as a **thin compatibility layer** (route constants/helpers) without changing runtime flow.

### Rationale
- Auth/session redirects and deep-link callback behavior are regression-sensitive; extraction already carries enough risk.
- `HomeScreen` currently owns mixed concerns (tabs, badges, feature launch points); routing migration is safer after decomposition.
- Preserving navigation semantics simplifies parity testing (same entry points, same back-stack behavior).

### Compatibility requirements (must hold throughout)
- `together://login-callback` remains configured and functional; no change to redirect URI expectations in client flow.
- `AuthGate` continues to react to auth state changes and route unauthenticated users to welcome/auth flow.
- Existing feature entry points from Home remain reachable (Pairing, Chat, Memories, Location, Notes, Diary/Profile flows as currently exposed).
- Back behavior (including home tab history handling) remains unchanged until a dedicated navigation refactor is approved.

### Post-refactor follow-up (separate phase)
- Evaluate `go_router` after Wave 7 for: declarative auth redirects, deep-link centralization, and testable route guards.
- If adopted, migrate in slices: auth gate/redirects first, then feature routes, then nested/home tab navigation.

---

## 8. Risk Mitigation

| Risk | Classification | Impact | Mitigation | Verification signal |
|---|---|---|---|---|
| Break auth/session routing during `AuthGate`/`AuthScreen` extraction | F-Auth/B | Users cannot sign in/up, get stuck on splash/welcome, or lose session redirects | Move auth code with minimal logic edits; preserve `onAuthStateChange` subscription path; keep error mapping behavior; avoid touching callback URI/config | Manual sign-in/sign-up/reset/resend and cold-start session restore pass |
| Supabase initialization/order regression | B/C | Null client access, startup crashes, missing session stream | Keep single bootstrap path; do not create second `Supabase.initialize`; preserve service init ordering; retain `Supabase.instance.client` singleton access | App launches cleanly; `flutter analyze` clean; no init exceptions in smoke run |
| `together://login-callback` deep-link/auth callback breakage | F-Auth/B | Email verification/reset/login callback fails | Treat callback URI as invariant; no auth redirect/deep-link refactor in extraction waves; document and re-test callback-dependent flows | Password reset / verification flows still return to app session correctly |
| Localization regression (uz/en, default locale, auth toggle) | C/F-Auth/F-Home | Wrong default locale, missing translations, broken toggle | Preserve `supportedLocales`, default `Locale('uz')`, and `context.tr(...)` usage; avoid string key churn during moves | Auth/Home screens render expected localized labels in uz/en |
| Realtime subscription leaks or duplicate listeners | F-Notif/F-Chat | Duplicate notifications/messages, memory leaks, stale UI updates | Preserve explicit subscribe/unsubscribe lifecycle; ensure one owner per channel/stream; move disposal logic with widget/service extraction | Notification insert/read behavior stable across navigation/reopen; no duplicate events observed |
| Pair disconnect side-effect regression (location sharing not stopped) | F-Disc/F-Loc | Privacy/safety issue: sharing may continue after disconnect | Keep disconnect RPC branching identical; preserve `LocationSharingService.stop(...)` call on successful disconnect; isolate but do not redesign flow | Successful disconnect stops sharing; cancel/decline paths do not stop incorrectly |
| Hidden behavior changes in direct Supabase queries/RPCs | F-Home/F-Pair/F-Notif/F-Disc | Data mismatch, broken partner status, notification errors | Extract repository wrappers with same table/RPC names, filters, and response handling; no schema/client-contract changes | Feature smoke tests match pre-refactor behavior; backend contract consistency preserved |
| Navigation/back behavior regressions in Home shell | F-Home/B | Broken tab history, unreachable screens, confusing back stack | Preserve tab index/history logic until Wave 7; move UI incrementally; avoid simultaneous router migration | Manual navigation across all home tabs/features and Android/system back behavior passes |
| Large-file merge conflicts / review fatigue | Process | Slowdowns and hidden regressions | Use small wave-based PRs, move-only commits where possible, and avoid opportunistic rewrites | PRs remain reviewable; `flutter analyze` passes per wave |

### Mandatory safety constraints (from project rules)
- **Do not modify backend contracts or disable RLS** as part of this refactor.
- **Never expose `service_role` keys** in Flutter/client modules.
- **Preserve pair-scoped access assumptions** in client queries/UI (no cross-pair data exposure).
- **Location sharing must remain explicit-consent only**; no hidden/background tracking behavior changes.
- **No destructive data operations** and no unrelated feature rewrites during extraction.

---

## 9. Verification Checklist

### 9.1 Per-wave quality gates (required before moving to next wave)
- [ ] `flutter analyze` passes (no new analyzer errors introduced by the wave)
- [ ] Changed files compile and app launches to `AuthGate` without startup/init exceptions
- [ ] Extraction is behavior-preserving (no intentional UX/logic changes bundled in)
- [ ] Imports/paths updated; no stale references to moved files/classes remain
- [ ] Realtime/listener lifecycle preserved where applicable (`dispose`/unsubscribe parity)
- [ ] Wave notes captured (what moved, what remains, follow-ups)

### 9.2 Targeted checks by wave
- **Wave 1 (Core/Bootstrap):** app starts, Supabase init succeeds once, theme loads, location service init hook still runs in expected order
- **Wave 2 (Auth):** welcome/auth routing, sign-in, sign-up validation (email/6-char password/confirm), password reset, resend verification, locale toggle (`uz/en`), session redirect to home
- **Wave 3 (Pairing):** pairing screen navigation, paired/unpaired state handling, partner/profile resolution, no regression in home pairing status display
- **Wave 4 (Chat):** chat screen opens from home, history loads, send flow works, realtime updates behave as before (environment permitting)
- **Wave 5 (Memories/Location/Diary):** memories screen loads, location screen opens, location sharing start/stop and consent flow unchanged, diary screen/navigation/data render unchanged
- **Wave 6 (Notifications/Disconnect):** notifications fetch/display, unread badge/count, mark-read, realtime inserts, disconnect status/request/cancel/decline flows, `LocationSharingService.stop(...)` on successful disconnect
- **Wave 7 (Shell):** `main.dart` reduced to shell responsibilities, navigation/tab behavior parity, no dead legacy code paths left in runtime flow

### 9.3 End-to-end smoke regression (post-Wave 7 / release candidate for refactor)
- [ ] **Auth flow:** cold start -> auth gate routing, login, logout, session restore, password reset path, `together://login-callback` compatibility preserved
- [ ] **Home shell:** bottom navigation/tab switching, back behavior/tab history, profile load/edit/avatar flows
- [ ] **Pairing:** pair/connect status and navigation to pairing flow
- [ ] **Chat:** open/load/send/receive (basic realtime smoke)
- [ ] **Memories:** open/list/load basic interactions
- [ ] **Location:** open screen, explicit consent flow, start/stop sharing behavior unchanged
- [ ] **Notes:** local-only notes screen opens and persists local behavior
- [ ] **Diary:** shared diary entries screen opens and renders expected data/state handling
- [ ] **Notifications:** panel/screen open, unread badge, mark read, realtime update behavior
- [ ] **Disconnect:** status/request/cancel/decline flows; successful disconnect stops location sharing
- [ ] **Localization:** default locale `uz`, `en` available, visible labels/toggles still correct
- [ ] **Hot reload/restart:** no state/bootstrap regressions after refactor (manual dev smoke)

### 9.4 Optional but recommended (when environment/tooling available)
- [ ] Run relevant Flutter tests for touched features/modules (if present)
- [ ] Run formatting/lints used by the repo (if configured) in addition to `flutter analyze`
- [ ] Manual two-user/pair validation for realtime, pairing, notifications, and disconnect flows
- [ ] Offline/reconnect smoke for features with local/realtime behavior (especially notes, chat/location-related flows)

### 9.5 Completion reporting for each refactor wave (documentation/PR summary)
1. Frontend changes (files moved/extracted, UI/state wiring updates)
2. Backend changes (expected: none for Phase G refactor; explicitly state if none)
3. New migrations (expected: none; explicitly state if none)
4. Security changes (expected: none; confirm no RLS/auth/callback/consent regressions)
5. Tests/checks performed (`flutter analyze`, manual smoke cases, any tests run)
6. Remaining issues / deferred follow-ups (e.g., router migration, state-management ADR)
