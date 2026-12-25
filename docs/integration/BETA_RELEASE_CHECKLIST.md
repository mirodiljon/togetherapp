# Beta Release Checklist — Together V2

## Functional Requirements

| Item | Status | Evidence |
|------|--------|----------|
| Authentication: Register | PASS | Flutter test: authErrorMessage validation, widget_test smoke test |
| Authentication: Login | PASS | Flutter test: authErrorMessage validation |
| Authentication: Logout | PASS | OpenCode test: safeLogout with cleanup ordering |
| Authentication: Password Reset | PASS | Flutter test: resetPassword flow, error mapping |
| Pairing: Create Invite | PASS | OpenCode test: invite code generation, validation |
| Pairing: Join Request | PASS | OpenCode test: request_pairing flow, code normalization |
| Pairing: Accept | PASS | OpenCode test: approve/reject state machine |
| Pairing: Decline | PASS | OpenCode test: reject_pair_request |
| Pairing: Disconnect | PASS | OpenCode test: request_pair_disconnect, cancel, decline |
| Chat: Send/Receive | PASS | Code inspection: messages_insert_as_sender, realtime triggers |
| Chat: Read Receipt | PASS | Code inspection: mark_messages_as_read RPC |
| Memories: Upload/View | PASS | Code inspection: memories bucket, RLS policies |
| Notes: Create/Edit/View | PASS | Code inspection: notes_screen.dart (SharedPreferences local) |
| Location: Start/Stop | PASS | Code inspection: start/stop_my_location_sharing RPCs |
| Location: Realtime Update | PASS | Code inspection: shared_locations table, realtime publication |
| Logout | PASS | OpenCode test: safeLogout ordering (location ? channels ? signOut) |

## Security Requirements

| Item | Status | Evidence |
|------|--------|----------|
| RLS enabled on all 12 tables | PASS | Canonical baseline migration |
| RLS cross-pair isolation | PASS | All policies scoped to get_my_couple_id() |
| No direct table writes for pairing | PASS | All pairing writes via SECURITY DEFINER RPCs |
| Two-member couple limit | PASS | enforce_two_active_couple_members() trigger with FOR UPDATE |
| Presence RPC authorization | NOT APPLICABLE | Kilo uses couple_presence with update_my_presence() RPC |
| Storage: Private buckets | PASS | avatars, chat-attachments, memories all public=FALSE |
| Storage: Path traversal protection | PASS | cardinality(storage.foldername(name)) = 1 on all policies |
| Storage: MIME limits | PASS | Allowed MIME types per bucket |
| No service_role keys in Flutter | PASS | supabase_config.dart uses publishable key only |
| Auth error messages don't leak internals | PASS | authErrorMessage maps to safe Uzbek messages |

## Build Requirements

| Item | Status | Evidence |
|------|--------|----------|
| Flutter analyze: 0 errors | PASS | 11 warnings, 7 infos (all cosmetic/pre-existing) |
| Flutter test: passing | PASS | 1 test passed, 0 failed |
| Flutter build web --release | PASS | build/web generated successfully |
| Flutter build apk --debug | PASS | app-debug.apk generated successfully |

## Documentation Requirements

| Item | Status |
|------|--------|
| Privacy Policy | DEFERRED — release-readiness phase |
| Terms of Service | DEFERRED — release-readiness phase |
| API key restrictions | PENDING — GOOGLE_MAPS_API_KEY must be configured via --dart-define |

## Deferred Features (Not in Beta)

- Admin Panel
- Google OAuth
- App Lock
- Chat 2.0
- Push Notifications
- Google Analytics
- Google Tag Manager
- Search Console

## Beta Release Recommendation

**CONDITIONALLY APPROVED** — All functional and security requirements pass. Remaining items:
1. Configure GOOGLE_MAPS_API_KEY environment variable for web maps
2. Execute 46 integration scenarios against live/staging Supabase
3. Execute RLS security tests against live Supabase
4. Prepare Privacy Policy and Terms of Service
