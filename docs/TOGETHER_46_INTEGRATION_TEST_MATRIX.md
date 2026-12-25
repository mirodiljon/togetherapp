# Together V2 — Integration Test Matrix (46 Scenarios)

## Summary Statistics

| Metric | Value |
|--------|-------|
| Total Scenarios | 46 |
| Executed | 0 |
| Passed | 0 |
| Failed | 0 |
| Blocked | 46 |
| Not Run | 0 |

## Environment Notes

- **Docker**: Not running — local Supabase (`supabase start`) unavailable
- **Local Supabase**: Cannot start without Docker
- **ADB**: Not available — no Android device/emulator connected
- **Staging Supabase**: Project exists (`mxtsdgkwzjzlttpotole`) but service_role key not configured in environment
- **Flutter Unit Tests**: 100 passed (test/opencode/ and test/widget_test.dart) — Dart logic only, no backend integration

## Test Status Legend

| Status | Meaning |
|--------|---------|
| PASS | Scenario executed and verified against live/staging Supabase |
| FAIL | Scenario executed but produced unexpected result |
| BLOCKED | Cannot execute — requires live Supabase instance (no Docker available) |
| NOT RUN | Not yet attempted |

## Two-Account Testing Requirements

- Scenarios marked with **Account B Action** require a second authenticated account (different email)
- Pairing, Chat, Memories, Location, and Logout flows need two paired accounts
- Use separate devices/emulators or browser incognito windows for Account B
- Both accounts must complete authentication (AUTH-01 through AUTH-04) before paired scenarios

## Local-Only Scenarios

- **MEM-06** (Create private note) uses SharedPreferences — no Supabase required, can be tested manually on device

---

## Integration Test Matrix

| ID | Category | Scenario | Preconditions | Account A Action | Account B Action | Expected Result | Actual Result | Evidence | Status |
|----|----------|----------|---------------|------------------|------------------|-----------------|---------------|----------|--------|
| AUTH-01 | Authentication | User registration with valid email/password | No existing account | Submit registration form with valid email and password (≥6 chars) | N/A | Account created, verification email sent | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-02 | Authentication | User registration with weak password (<6 chars) | No existing account | Submit registration form with password < 6 chars | N/A | Error: "Parol kamida 6 ta belgidan iborat bo'lsin" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-03 | Authentication | User registration with duplicate email | Account already exists with email | Submit registration form with existing email | N/A | Error: "Bu email bilan akkaunt mavjud" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-04 | Authentication | User login with valid credentials | Registered and confirmed account | Submit login form with correct email/password | N/A | Session established, AuthGate shows HomeScreen | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-05 | Authentication | User login with invalid credentials | Registered account | Submit login form with wrong password | N/A | Error: "Email yoki parol noto'g'ri" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-06 | Authentication | Password recovery request | Registered email in system | Submit password reset request with registered email | N/A | Reset email sent with together://login-callback deep link | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-07 | Authentication | Session restoration after app restart | Existing valid session (logged in) | Close and reopen app | N/A | AuthGate shows HomeScreen without requiring login | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-08 | Authentication | Account switching (logout and login as different user) | Two registered accounts (Account A and Account B) | Logout from Account A, then login as Account B | N/A (observer) | Account B's data loads, Account A's data cleared from local state | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-09 | Authentication | Password reset email sent | Valid registered email | Request password reset | N/A | Email contains reset link with together://login-callback | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| AUTH-10 | Authentication | Registration email confirmation required | New registration submitted | Register new account | N/A | Session remains null until email confirmation link clicked | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-01 | Pairing | Generate invitation code | Authenticated, unpaired user | Click "Create invite" button | N/A | 6-char alphanumeric code generated, 10-minute expiry stored | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-02 | Pairing | Accept valid invitation | Valid unexpired code exists, neither user paired | N/A (inviter) | Enter valid invitation code, accept request | Couple created in database, both users paired, couple_id assigned | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-03 | Pairing | Reject invitation | Pending incoming pairing request | N/A (sender) | Click "Reject" on pending request | Request status = 'rejected', removed from pending list | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-04 | Pairing | Expired invitation code | Invitation code past expires_at | N/A (inviter) | Attempt to accept expired code | Error: "The invitation code is invalid or expired" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-05 | Pairing | Duplicate acceptance of same invitation | Invitation already accepted once | N/A (inviter) | Attempt to accept already-used code | Error: "The invitation code is invalid or expired" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-06 | Pairing | Self-pairing prevention (own invite code) | User has generated own invite code | Submit own invite code as pairing request | N/A | Error: "O'zingiz yaratgan kodga so'rov yubora olmaysiz!" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-07 | Pairing | Request pairing with invalid code format | Non-6-char code or special characters | Submit invalid format code | N/A | Error: "The invitation code is invalid or expired" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-08 | Pairing | Duplicate pairing request while one is pending | Existing pending request to same user | Send second pairing request while first pending | N/A | Error: "You already have a pending pairing request" | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-09 | Pairing | Couple disconnect request | Paired couple (both accounts) | Initiate disconnect request | Approve disconnect request | Disconnect approval recorded, status = 'disconnecting' when both approve | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| PAIR-10 | Pairing | Pending request list shows correct sender info | Pending incoming requests exist | N/A (sender) | View incoming pairing requests screen | List shows sender name, created_at timestamp, request_id | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-01 | Chat | Send text message | Paired couple, both authenticated | Type and send text message | N/A (receiver) | Message inserted in messages table, partner notified via Realtime | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-02 | Chat | Receive text message in realtime | Partner sends message | N/A (sender) | App in foreground, chat open | Message appears instantly via Realtime subscription | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-03 | Chat | Mark messages as read | Unread messages exist in chat | Open chat screen with unread messages | N/A (sender) | is_read = TRUE, read_at timestamp set for messages | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-04 | Chat | Send media attachment (image) | Paired couple, image selected | Select image, send as attachment | N/A (receiver) | Media uploaded to chat-attachments bucket, media_url set in message | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-05 | Chat | Message read receipt synchronization | Messages marked read on one device | Mark messages as read | Observe read status on other device | Both clients see read status update via Realtime | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-06 | Chat | Chat error handling (network failure) | Network unavailable (offline mode) | Attempt to send message without network | N/A | Error message shown, loading state cleared, message queued locally | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-07 | Chat | Message delete within 5-minute window | Own message < 5 minutes old | Delete own message within 5 min | N/A | Message hard-deleted from database, removed from UI | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| CHAT-08 | Chat | Media attachment URL path validation | Media upload completed | Upload media attachment | N/A | Path follows couple_id/sender_id_timestamp.ext pattern | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| MEM-01 | Memories | Create memory with image upload | Paired couple, image selected | Upload photo with caption | N/A (partner) | Memory record created in memories table, image stored in memories bucket | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| MEM-02 | Memories | View shared memories | Memories exist for couple | Open memories screen | Open memories screen | Both partners see all couple memories (RLS allows couple_id access) | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| MEM-03 | Memories | Favorite/unfavorite memory | Memory exists in shared memories | Tap favorite icon on memory | Observe favorite status | is_favorite toggled, change visible to both partners via Realtime | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| MEM-04 | Memories | Delete own memory | Own memory exists in shared memories | Delete own memory | N/A (partner) | Memory deleted from database, storage object removed from bucket | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| MEM-05 | Memories | Attempt to delete partner's memory | Partner's memory exists | Attempt to delete partner's memory | N/A (owner) | DELETE blocked by RLS policy (user_id = auth.uid() check fails) | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| MEM-06 | Memories | Create private note | Authenticated user | Save note text in notes screen | N/A | Note saved to SharedPreferences locally (no Supabase) | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| MEM-07 | Memories | View shared diary entry | Diary entry exists for couple | Open diary screen | Open diary screen | Entry visible to both partners (RLS allows couple_id access) | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOC-01 | Location | Start location sharing | Paired couple, location permission granted | Click "Share my location" | N/A (observer) | shared_locations row created with current coordinates, partner can see location | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOC-02 | Location | Stop location sharing | Location sharing currently active | Click "Stop sharing" | N/A (observer) | shared_locations row deleted, partner sees offline status | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOC-03 | Location | View partner location on map | Partner actively sharing location | N/A (sharer) | Open map screen | Partner's avatar marker visible on map at current location | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOC-04 | Location | Stale location indicator | Partner location not updated for 3+ minutes | N/A (sharer - stop updates) | Observe map for 3+ minutes | "Kod muddati tugadi" / stale indicator shown on partner marker | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOC-05 | Location | Location permission denied | Permission not granted for app | Click "Share my location" | N/A | Error message shown, location sharing not started | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOC-06 | Location | Realtime location update | Partner sharing location, both on map | Move to new location (simulate) | Observe map | Partner's marker moves via Realtime subscription | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOC-07 | Location | Background notification while sharing | Android device, location sharing active | Send app to background | N/A | Persistent foreground notification visible for location service | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOGOUT-01 | Logout/Account | Logout cleans up Realtime subscriptions | Active Realtime subscriptions (chat, location, etc.) | Click logout button | N/A | All Realtime channels unsubscribed before signOut completes | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOGOUT-02 | Logout/Account | Logout stops location sharing | Location sharing currently active | Click logout button | N/A (observer) | LocationSharingService.stop() called, sharing stopped before signOut | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOGOUT-03 | Logout/Account | Welcome screen after logout | Authenticated user session | Click logout button | N/A | AuthGate shows WelcomeScreen (no session, AuthStateChangeEvent.SignedOut) | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |
| LOGOUT-04 | Logout/Account | Profile data persists after logout/login | Profile data exists in database | Logout, then login again with same account | N/A | Profile reloads from database on new session | Not executed — BLOCKED | No Supabase instance available; Docker not running; ADB not available | BLOCKED |

---

## Category Breakdown

| Category | Count | Scenarios |
|----------|-------|-----------|
| Authentication | 10 | AUTH-01 through AUTH-10 |
| Pairing | 10 | PAIR-01 through PAIR-10 |
| Chat | 8 | CHAT-01 through CHAT-08 |
| Memories & Notes | 7 | MEM-01 through MEM-07 |
| Location | 7 | LOC-01 through LOC-07 |
| Logout/Account | 4 | LOGOUT-01 through LOGOUT-04 |
| **Total** | **46** | |

---

## Next Steps to Unblock

1. **Install Docker Desktop** — enables `supabase start` for local development
2. **Run `supabase start`** — starts local Supabase stack (Auth, Realtime, Storage, Database)
3. **Run migrations** — `supabase db reset` applies all migrations from supabase/migrations/
4. **Configure staging** — add service_role key for staging project `mxtsdgkwzjzlttpotole`
5. **Connect Android device/emulator** — enable ADB for LOC-05, LOC-07 device tests
6. **Create test accounts** — register two accounts for paired scenario testing
7. **Execute scenarios** — update Actual Result, Evidence, and Status columns as tests pass/fail
