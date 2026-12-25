# Location Privacy Audit — Together V2 Phase 7

## Overview

This audit reviews the location sharing implementation for privacy compliance, consent handling, and security.

## Location Data Flow

1. User explicitly taps "Start sharing" on LocationScreen
2. App checks GPS/location service availability
3. App checks location permission (LocationPermission.whileInUse or always)
4. If permission denied, app requests permission
5. If granted, app calls `start_my_location_sharing()` RPC
6. RPC inserts/updates `shared_locations` row with user_id, couple_id, updated_at
7. Partner views location via Realtime stream on `shared_locations` table
8. User taps "Stop sharing" to delete row and revoke access

## Consent Controls

| Control | Implementation | Status |
|---------|---------------|--------|
| Explicit opt-in | User must tap "Start sharing" button | ✅ Verified in code |
| Explicit opt-out | User must tap "Stop sharing" button | ✅ Verified in code |
| Permission check | Geolocator.checkPermission() before sharing | ✅ Verified in code |
| Service availability | Geolocator.isLocationServiceEnabled() | ✅ Verified in code |
| Web limitation notice | Browser-only location, no background after closure | ✅ Documented in code |
| Android foreground service | Persistent notification while sharing | ✅ Verified in AndroidManifest.xml |

## Data Minimization

| Data Element | Collected | Stored | Shared With | Retention |
|-------------|-----------|--------|-------------|-----------|
| Latitude/Longitude | Yes (when sharing) | shared_locations table | Partner only | Until stop sharing |
| Updated timestamp | Yes | shared_locations.updated_at | Partner only | Until stop sharing |
| Accuracy | No | N/A | N/A | N/A |
| Address/geocode | No | N/A | N/A | N/A |
| Location history | No | N/A | N/A | N/A |

## Access Control

| Accessor | Can Read Location | Can Write Location | Mechanism |
|----------|-------------------|-------------------|-----------|
| User (self) | ✅ | ✅ (via RPC only) | RLS + SECURITY DEFINER RPC |
| Partner | ✅ | ❌ | RLS (couple_id = get_my_couple_id()) |
| Unrelated user | ❌ | ❌ | RLS (couple_id filter) |
| Unauthenticated | ❌ | ❌ | RLS (authenticated only) |
| Service role | ✅ | ✅ | Direct DB access (cleanup only) |

## RLS Policy Verification

| Policy | SQL Clause | Verified |
|--------|------------|----------|
| shared_locations_select_active_couple | `couple_id = public.get_my_couple_id()` | ✅ Code inspection |
| No INSERT policy on shared_locations | RPC-mediated writes only | ✅ Code inspection |
| No UPDATE policy on shared_locations | RPC-mediated writes only | ✅ Code inspection |
| No DELETE policy on shared_locations | RPC-mediated stop via `stop_my_location_sharing()` | ✅ Code inspection |

## RPC Authorization

### start_my_location_sharing()
- Checks `auth.uid() IS NULL` → DENIED
- Checks `get_my_couple_id() IS NULL` → DENIED (must be in active couple)
- INSERT with `ON CONFLICT (user_id) DO UPDATE`
- ✅ Secure

### update_my_location(lat, lng)
- Checks `auth.uid() IS NULL` → DENIED
- Validates lat between -90 and 90, lng between -180 and 180
- Checks `get_my_couple_id()` matches
- UPDATE with WHERE user_id = auth.uid()
- ✅ Secure

### stop_my_location_sharing()
- Checks `auth.uid() IS NULL` → DENIED
- DELETE WHERE user_id = auth.uid()
- ✅ Secure (user can only delete their own row)

## Background Location

### Android
- Foreground service with `android:foregroundServiceType="location"` ✅
- Persistent notification required ✅
- `ACCESS_BACKGROUND_LOCATION` permission ✅
- `FOREGROUND_SERVICE_LOCATION` permission ✅
- User can stop sharing at any time ✅

### Web
- Location updates only while browser tab is open ✅
- No reliable background tracking after tab closure ✅ (documented limitation)
- Browser permission model applies ✅

### iOS
- Platform-specific background limitations documented ✅
- Not implemented in current codebase ✅ (no false claims)

## Privacy Risks

| Risk | Severity | Mitigation | Status |
|------|----------|------------|--------|
| Location shared without consent | P0 | Explicit opt-in button required | ✅ Mitigated |
| Location accessible after stop | P1 | DELETE on stop, Realtime stream stops | ✅ Mitigated |
| Unrelated user accesses location | P0 | RLS couple_id filter | ✅ Mitigated |
| Background tracking on web after closure | P1 | Documented limitation, browser-enforced | ✅ Documented |
| Location history retained indefinitely | P2 | Row deleted on stop, no history table | ✅ Mitigated |
| Coordinates logged in plaintext | P2 | Database encryption at rest (Supabase) | ✅ Supabase-managed |

## Stale Location Handling

| Aspect | Implementation |
|--------|---------------|
| Stale threshold | 2 minutes (`_staleAfter` constant) |
| Stale check | Every 20 seconds via Timer |
| Visual indicator | Stale marker/label on map |
| Realtime cleanup | Stream emits updates, stale status shown |

## Realtime Subscription

| Aspect | Implementation |
|--------|---------------|
| Channel | `shared_locations` table, filtered by `couple_id` |
| Primary key | `user_id` |
| Cleanup on dispose | `_mapController?.dispose()`, timer cancelled |
| Cleanup on logout | LocationSharingService.stop() called before signOut |

## Conclusion

The location sharing implementation is privacy-compliant:
- ✅ Explicit consent required for sharing
- ✅ Explicit revocation available at any time
- ✅ Data limited to coordinates + timestamp
- ✅ Shared only with paired partner
- ✅ RLS enforces couple-level isolation
- ✅ No hidden tracking
- ✅ Background behavior documented per platform
- ✅ Realtime subscriptions properly cleaned up

**Location Privacy: APPROVED** (subject to live testing against Supabase instance)
