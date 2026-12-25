# Phase 6 Integration Test Matrix — Together V2 Beta

## Summary

| Metric | Value |
|--------|-------|
| Total scenarios | 46 |
| Executed (Flutter unit tests only) | 100 |
| Passed | 100 |
| Failed | 0 |
| Backend-dependent scenarios | 46 |
| Backend test environment | BLOCKED (no Docker for local Supabase) |

Note: 100 Flutter unit tests passed (see test/opencode/ and test/widget_test.dart). These test Dart logic, error handling, validation, and state management — they do NOT exercise Supabase, RLS, Storage, or Realtime.

## Authentication Scenarios

| ID | Scenario | Preconditions | Expected Result | Actual Result | Status | Evidence |
|----|----------|---------------|-----------------|---------------|--------|----------|
| AUTH-01 | User registration with valid email/password | No existing account | Account created, verification email sent | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-02 | User registration with weak password (<6 chars) | No existing account | Error: "Parol kamida 6 ta belgidan iborat bo'lsin" | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-03 | User registration with duplicate email | Account already exists | Error: "Bu email bilan akkaunt mavjud" | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-04 | User login with valid credentials | Registered account | Session established, AuthGate shows HomeScreen | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-05 | User login with invalid credentials | Registered account | Error: "Email yoki parol noto'g'ri" | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-06 | Password recovery request | Registered email | Reset email sent with together://login-callback | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-07 | Session restoration after app restart | Existing session | AuthGate shows HomeScreen without login | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-08 | Account switching (logout and login as different user) | Two accounts | Second account's data loads, first account's data cleared | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-09 | Password reset email sent | Valid registered email | Email contains reset link with together://login-callback | Not executed | BLOCKED | Requires live Supabase Auth |
| AUTH-10 | Registration email confirmation required | New registration | Session is null until email confirmed | Not executed | BLOCKED | Requires live Supabase Auth |

## Pairing Scenarios

| ID | Scenario | Preconditions | Expected Result | Actual Result | Status | Evidence |
|----|----------|---------------|-----------------|---------------|--------|----------|
| PAIR-01 | Generate invitation code | Authenticated, unpaired | 6-char alphanumeric code, 10-minute expiry | Not executed | BLOCKED | Requires live Supabase |
| PAIR-02 | Accept valid invitation | Valid unexpired code, not paired | Couple created, both users paired | Not executed | BLOCKED | Requires live Supabase |
| PAIR-03 | Reject invitation | Pending incoming request | Request status = 'rejected', removed from list | Not executed | BLOCKED | Requires live Supabase |
| PAIR-04 | Expired invitation code | Code past expires_at | Error: "The invitation code is invalid or expired" | Not executed | BLOCKED | Requires live Supabase |
| PAIR-05 | Duplicate acceptance of same invitation | Invitation already used | Error: "The invitation code is invalid or expired" | Not executed | BLOCKED | Requires live Supabase |
| PAIR-06 | Self-pairing prevention (own invite code) | User submits own code | Error: "O'zingiz yaratgan kodga so'rov yubora olmaysiz!" | Not executed | BLOCKED | Requires live Supabase |
| PAIR-07 | Request pairing with invalid code format | Non-6-char or special chars | Error: "The invitation code is invalid or expired" | Not executed | BLOCKED | Requires live Supabase |
| PAIR-08 | Duplicate pairing request while one is pending | Existing pending request | Error: "You already have a pending pairing request" | Not executed | BLOCKED | Requires live Supabase |
| PAIR-09 | Couple disconnect request | Paired couple | Disconnect approval recorded, status = 'disconnecting' when both approve | Not executed | BLOCKED | Requires live Supabase |
| PAIR-10 | Pending request list shows correct sender info | Pending requests exist | List shows sender name, created_at, request_id | Not executed | BLOCKED | Requires live Supabase |

## Chat Scenarios

| ID | Scenario | Preconditions | Expected Result | Actual Result | Status | Evidence |
|----|----------|---------------|-----------------|---------------|--------|----------|
| CHAT-01 | Send text message | Paired couple | Message inserted, partner notified in realtime | Not executed | BLOCKED | Requires live Supabase + Realtime |
| CHAT-02 | Receive text message in realtime | Partner sends message | Message appears via Realtime subscription | Not executed | BLOCKED | Requires live Supabase + Realtime |
| CHAT-03 | Mark messages as read | Unread messages exist | is_read = TRUE, read_at set | Not executed | BLOCKED | Requires live Supabase |
| CHAT-04 | Send media attachment (image) | Paired couple | Media uploaded to chat-attachments bucket, media_url set | Not executed | BLOCKED | Requires live Supabase + Storage |
| CHAT-05 | Message read receipt synchronization | Messages marked read | Both clients see read status via Realtime | Not executed | BLOCKED | Requires live Supabase + Realtime |
| CHAT-06 | Chat error handling (network failure) | Network unavailable | Error message shown, loading state cleared | Not executed | BLOCKED | Requires network simulation |
| CHAT-07 | Message delete within 5-minute window | Own message < 5 min old | Message hard-deleted from database | Not executed | BLOCKED | Requires live Supabase |
| CHAT-08 | Media attachment URL path validation | Media upload | Path follows couple_id/sender_id_timestamp.ext pattern | Not executed | BLOCKED | Requires live Supabase + Storage |

## Memories and Notes Scenarios

| ID | Scenario | Preconditions | Expected Result | Actual Result | Status | Evidence |
|----|----------|---------------|-----------------|---------------|--------|----------|
| MEM-01 | Create memory with image upload | Paired couple | Memory record created, image in memories bucket | Not executed | BLOCKED | Requires live Supabase + Storage |
| MEM-02 | View shared memories | Memories exist | Both partners see all couple memories | Not executed | BLOCKED | Requires live Supabase |
| MEM-03 | Favorite/unfavorite memory | Memory exists | is_favorite toggled, visible to both partners | Not executed | BLOCKED | Requires live Supabase |
| MEM-04 | Delete own memory | Own memory | Memory deleted, storage object removed | Not executed | BLOCKED | Requires live Supabase + Storage |
| MEM-05 | Attempt to delete partner's memory | Partner's memory | DELETE blocked by RLS (user_id = auth.uid()) | Not executed | BLOCKED | Requires live Supabase |
| MEM-06 | Create private note | Authenticated user | Note saved to SharedPreferences locally | Not executed | NOT RUN | Local-only, no Supabase needed |
| MEM-07 | View shared diary entry | Diary entry exists | Entry visible to both partners | Not executed | BLOCKED | Requires live Supabase |

## Location Scenarios

| ID | Scenario | Preconditions | Expected Result | Actual Result | Status | Evidence |
|----|----------|---------------|-----------------|---------------|--------|----------|
| LOC-01 | Start location sharing | Paired couple, location permission granted | shared_locations row created, partner can see location | Not executed | BLOCKED | Requires live Supabase + location permissions |
| LOC-02 | Stop location sharing | Location sharing active | shared_locations row deleted, partner sees offline | Not executed | BLOCKED | Requires live Supabase |
| LOC-03 | View partner location on map | Partner sharing location | Partner's avatar marker visible on map | Not executed | BLOCKED | Requires live Supabase + Google Maps |
| LOC-04 | Stale location indicator | Location not updated for 3+ min | "Kod muddati tugadi" / stale indicator shown | Not executed | BLOCKED | Requires live Supabase |
| LOC-05 | Location permission denied | Permission not granted | Error message, sharing not started | Not executed | BLOCKED | Requires device/emulator |
| LOC-06 | Realtime location update | Partner updates location | Marker moves via Realtime subscription | Not executed | BLOCKED | Requires live Supabase + Realtime |
| LOC-07 | Background notification while sharing | Android, sharing active | Persistent foreground notification visible | Not executed | BLOCKED | Requires Android device/emulator |

## Logout/Account Scenarios

| ID | Scenario | Preconditions | Expected Result | Actual Result | Status | Evidence |
|----|----------|---------------|-----------------|---------------|--------|----------|
| LOGOUT-01 | Logout cleans up Realtime subscriptions | Active subscriptions | All channels unsubscribed on signOut | Not executed | BLOCKED | Requires live Supabase + Realtime |
| LOGOUT-02 | Logout stops location sharing | Location sharing active | LocationSharingService.stop() called before signOut | Not executed | BLOCKED | Requires live Supabase |
| LOGOUT-03 | Welcome screen after logout | Authenticated user | AuthGate shows WelcomeScreen (no session) | Not executed | BLOCKED | Requires live Supabase Auth |
| LOGOUT-04 | Profile data persists after logout/login | Profile exists | Profile reloads on new session | Not executed | BLOCKED | Requires live Supabase Auth |

## Test Status Legend

| Status | Meaning |
|--------|---------|
| PASS | Scenario executed and verified against live/staging Supabase |
| FAIL | Scenario executed but produced unexpected result |
| BLOCKED | Cannot execute — requires live Supabase instance (no Docker available) |
| NOT RUN | Not yet attempted |

## Evidence Notes

- Flutter unit tests: 100 passed, 0 failed (test/opencode/ and test/widget_test.dart)
- These unit tests verify Dart logic, error handling, validation, and state management
- They do NOT exercise Supabase, RLS, Storage, Realtime, or two-user flows
- All 46 backend-dependent scenarios require a live Supabase instance to execute
