# Together App — Issues & Bugs Report

## Frontend Issues (Flutter/Dart)

### 1. Foreground service lifecycle mismatch (Critical)
**Files**: `lib/location_sharing_service.dart`, `lib/location_screen.dart`

The `LocationSharingService.start()` launches a foreground service via `FlutterForegroundTask`. The `LocationScreenState.dispose()` removes the task data callback but **never stops the service**. If the user navigates away without pressing Stop Sharing, the service keeps running — draining battery and continuing location tracking.

**Fix**: In `dispose()`, add:
```dart
if (!kIsWeb && await FlutterForegroundTask.isRunningService) {
  await FlutterForegroundTask.stopService();
}
```

### 2. Web location sharing — no centralized guard (Critical)
**File**: `lib/location_screen.dart` lines 148-162

`LocationSharingService.start()` throws `UnsupportedError` for web, but the web path uses `startWeb()`. No guard prevents accidental invocation of the wrong method across platforms.

**Fix**: Add a top-level check or central routing method in `LocationSharingService`.

### 3. Local invite code state can be stale (Moderate)
**File**: `lib/pairing_screen.dart`

`currentInviteCode` is stored locally after generation, but if the user navigates away and returns, the old/expired code may still be shown. There's no re-query on return.

**Fix**: Reload pairing status in `initState` or on screen return.

### 4. Stored path extraction is fragile (Low)
**File**: `lib/memories_screen.dart` lines 174-181

`_memoryStoragePath()` looks for a storage prefix that doesn't exist in stored paths (`$coupleId/$filename`). The function silently returns the path unchanged, which works but is brittle.

**Fix**: Return the raw image URL directly; remove the prefix-search logic.

## Backend Issues (Supabase/PostgreSQL)

### 5. Stale signed URLs not cleaned up client-side (Low)
Signed URLs expire at 3600s, but caches (`_signedMediaUrls`, `_signedMemoryUrls`) hold entries indefinitely until `DateTime.now()` + 55s passes. If the device is offline, expired URLs get reused. Minor: could cause "broken image" errors.

---

Total identified: **5 issues** (1 critical, 1 moderate, 3 low)
