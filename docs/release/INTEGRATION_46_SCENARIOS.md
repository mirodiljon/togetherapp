# Integration 46 Scenarios — Together V2 Phase 7

## Execution Status

All 46 integration scenarios are BLOCKED because they require a live Supabase instance with Auth, Realtime, and Storage. Docker is not installed, so supabase start cannot run.

**Total: 46 scenarios | Passed: 0 | Failed: 0 | Blocked: 46 | Not Run: 0**

## Authentication (10 scenarios)

| ID | Scenario | Environment | Steps | Expected | Actual | Status | Evidence |
|----|----------|-------------|-------|----------|--------|--------|----------|
| AUTH-01 | Register with valid email/password | Live Supabase | Submit registration form | Account created, verification email sent | N/A | BLOCKED | No Supabase instance |
| AUTH-02 | Register with weak password | Live Supabase | Submit password < 6 chars | Error message shown | N/A | BLOCKED | No Supabase instance |
| AUTH-03 | Register with duplicate email | Live Supabase | Use existing email | Error: email already exists | N/A | BLOCKED | No Supabase instance |
| AUTH-04 | Login with valid credentials | Live Supabase | Submit login form | Session established, HomeScreen shown | N/A | BLOCKED | No Supabase instance |
| AUTH-05 | Login with invalid credentials | Live Supabase | Wrong password | Error: invalid credentials | N/A | BLOCKED | No Supabase instance |
| AUTH-06 | Password recovery request | Live Supabase | Submit registered email | Reset email sent | N/A | BLOCKED | No Supabase instance |
| AUTH-07 | Session restoration | Live Supabase | Restart app after login | AuthGate shows HomeScreen | N/A | BLOCKED | No Supabase instance |
| AUTH-08 | Account switching | Live Supabase | Logout, login as different user | New user's data loads | N/A | BLOCKED | No Supabase instance |
| AUTH-09 | Password reset email | Live Supabase | Request reset link | Email with together://login-callback | N/A | BLOCKED | No Supabase instance |
| AUTH-10 | Email confirmation required | Live Supabase | New registration | Session null until confirmed | N/A | BLOCKED | No Supabase instance |

## Pairing (10 scenarios)

| ID | Scenario | Environment | Steps | Expected | Actual | Status | Evidence |
|----|----------|-------------|-------|----------|--------|--------|----------|
| PAIR-01 | Generate invitation code | Live Supabase | Click "Create invite" | 6-char code, 10-min expiry | N/A | BLOCKED | No Supabase instance |
| PAIR-02 | Accept valid invitation | Live Supabase | Enter valid unexpired code | Couple created, both paired | N/A | BLOCKED | No Supabase instance |
| PAIR-03 | Reject invitation | Live Supabase | Click reject on pending request | Request rejected, removed from list | N/A | BLOCKED | No Supabase instance |
| PAIR-04 | Expired invitation | Live Supabase | Use code past expires_at | Error: invalid or expired | N/A | BLOCKED | No Supabase instance |
| PAIR-05 | Duplicate acceptance | Live Supabase | Accept already-used invite | Error: invalid or expired | N/A | BLOCKED | No Supabase instance |
| PAIR-06 | Self-pairing prevention | Live Supabase | Submit own invite code | Error: cannot pair with yourself | N/A | BLOCKED | No Supabase instance |
| PAIR-07 | Invalid code format | Live Supabase | Submit non-6-char code | Error: invalid code | N/A | BLOCKED | No Supabase instance |
| PAIR-08 | Duplicate pending request | Live Supabase | Send request while one pending | Error: already have pending request | N/A | BLOCKED | No Supabase instance |
| PAIR-09 | Couple disconnect | Live Supabase | Both partners approve disconnect | Status = disconnecting | N/A | BLOCKED | No Supabase instance |
| PAIR-10 | Pending request list | Live Supabase | View incoming requests | List shows sender name, created_at | N/A | BLOCKED | No Supabase instance |

## Chat (8 scenarios)

| ID | Scenario | Environment | Steps | Expected | Actual | Status | Evidence |
|----|----------|-------------|-------|----------|--------|--------|----------|
| CHAT-01 | Send text message | Live Supabase + Realtime | Type and send message | Message inserted, partner notified | N/A | BLOCKED | No Supabase instance |
| CHAT-02 | Receive realtime message | Live Supabase + Realtime | Partner sends message | Message appears via subscription | N/A | BLOCKED | No Supabase instance |
| CHAT-03 | Mark messages as read | Live Supabase | Open chat with unread messages | is_read = TRUE, read_at set | N/A | BLOCKED | No Supabase instance |
| CHAT-04 | Send media attachment | Live Supabase + Storage | Select image, send | Uploaded to chat-attachments, media_url set | N/A | BLOCKED | No Supabase instance |
| CHAT-05 | Read receipt sync | Live Supabase + Realtime | Mark read on one device | Other device sees read status | N/A | BLOCKED | No Supabase instance |
| CHAT-06 | Network failure handling | Offline | Send message without network | Error shown, loading cleared | N/A | BLOCKED | Requires network simulation |
| CHAT-07 | Message delete within 5 min | Live Supabase | Delete own message < 5 min old | Message hard-deleted | N/A | BLOCKED | No Supabase instance |
| CHAT-08 | Media URL path validation | Live Supabase + Storage | Upload media | Path: couple_id/sender_id_timestamp.ext | N/A | BLOCKED | No Supabase instance |

## Memories and Notes (7 scenarios)

| ID | Scenario | Environment | Steps | Expected | Actual | Status | Evidence |
|----|----------|-------------|-------|----------|--------|--------|----------|
| MEM-01 | Create memory with image | Live Supabase + Storage | Upload photo with caption | Memory record + image in bucket | N/A | BLOCKED | No Supabase instance |
| MEM-02 | View shared memories | Live Supabase | Open memories screen | Both partners see all memories | N/A | BLOCKED | No Supabase instance |
| MEM-03 | Favorite memory | Live Supabase | Tap favorite on memory | is_favorite toggled | N/A | BLOCKED | No Supabase instance |
| MEM-04 | Delete own memory | Live Supabase + Storage | Delete own memory | Memory deleted, storage object removed | N/A | BLOCKED | No Supabase instance |
| MEM-05 | Delete partner's memory | Live Supabase | Attempt to delete partner's memory | Blocked by RLS (user_id = auth.uid()) | N/A | BLOCKED | No Supabase instance |
| MEM-06 | Create private note | Local (SharedPreferences) | Save note text | Note stored locally | N/A | NOT RUN | Local-only, can be tested manually |
| MEM-07 | View shared diary entry | Live Supabase | Open diary screen | Entry visible to both partners | N/A | BLOCKED | No Supabase instance |

## Location (7 scenarios)

| ID | Scenario | Environment | Steps | Expected | Actual | Status | Evidence |
|----|----------|-------------|-------|----------|--------|--------|----------|
| LOC-01 | Start location sharing | Live Supabase + Location permission | Click "Share my location" | shared_locations row created | N/A | BLOCKED | No Supabase instance |
| LOC-02 | Stop location sharing | Live Supabase | Click "Stop sharing" | shared_locations row deleted | N/A | BLOCKED | No Supabase instance |
| LOC-03 | View partner location | Live Supabase + Realtime | Partner shares location | Partner's avatar marker on map | N/A | BLOCKED | No Supabase instance |
| LOC-04 | Stale location indicator | Live Supabase | Location not updated 3+ min | Stale indicator shown | N/A | BLOCKED | No Supabase instance |
| LOC-05 | Location permission denied | Device/Emulator | Deny location permission | Error message, sharing not started | N/A | BLOCKED | Requires device/emulator |
| LOC-06 | Realtime location update | Live Supabase + Realtime | Partner updates location | Marker moves via subscription | N/A | BLOCKED | No Supabase instance |
| LOC-07 | Background notification | Android + Sharing active | App in background | Persistent notification visible | N/A | BLOCKED | Requires Android device |

## Logout/Account (4 scenarios)

| ID | Scenario | Environment | Steps | Expected | Actual | Status | Evidence |
|----|----------|-------------|-------|----------|--------|--------|----------|
| LOGOUT-01 | Logout cleans up Realtime | Live Supabase + Realtime | Click logout | All channels unsubscribed | N/A | BLOCKED | No Supabase instance |
| LOGOUT-02 | Logout stops location sharing | Live Supabase + Location active | Click logout | LocationSharingService.stop() called | N/A | BLOCKED | No Supabase instance |
| LOGOUT-03 | Welcome screen after logout | Live Supabase | Click logout | AuthGate shows WelcomeScreen | N/A | BLOCKED | No Supabase instance |
| LOGOUT-04 | Profile persists after login | Live Supabase | Logout, login again | Profile reloads | N/A | BLOCKED | No Supabase instance |

## Notes

- MEM-06 (Create private note) is local-only (SharedPreferences) and can be tested without Supabase
- All other scenarios require a live Supabase instance with Auth, Realtime, and Storage
- Manual device tests (LOC-05, LOC-07) require physical Android/iOS devices or emulators
