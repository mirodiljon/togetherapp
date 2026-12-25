# Runtime Bug Report — Together V2 Phase 7

## Bug 1: Welcome Screen MediaQuery Crash (P0 — FIXED)

### Symptom
```
dependOnInheritedWidgetOfExactType<MediaQuery>() was called before 
_WelcomeScreenState.initState() completed.
```

### Root Cause
`lib/welcome_screen.dart` `initState()` called `TogetherMotion.getDuration(context, ...)`, which internally calls `MediaQuery.of(context)` via `shouldReduceMotion()`. MediaQuery is not available during `initState()` before the first build frame.

### Files Affected
- `lib/welcome_screen.dart` (initState, lines 39-42)
- `lib/core/theme/together_motion.dart` (getDuration, lines 102-104)

### Fix Applied
Removed `TogetherMotion.getDuration(context, ...)` from `initState()`. The animation controller now uses `TogetherMotion.mediumSlow` directly without MediaQuery dependency.

### Before
```dart
final duration = TogetherMotion.getDuration(
  context,
  TogetherMotion.mediumSlow,
);
_controller = TogetherMotion.createController(
  vsync: this,
  duration: duration,
);
```

### After
```dart
_controller = TogetherMotion.createController(
  vsync: this,
  duration: TogetherMotion.mediumSlow,
);
```

### Verification
- `test/welcome_screen_test.dart` added as regression test
- All 102 Flutter tests pass (including 2 WelcomeScreen tests)
- Welcome Screen renders without crash

## Bug 2: Missing Logo Asset (P2 — FIXED)

### Symptom
`Image.asset('assets/images/together_logo.png')` references a non-existent asset file, causing asset load errors.

### Root Cause
The asset `assets/images/together_logo.png` is referenced in `lib/welcome_screen.dart` but is not declared in `pubspec.yaml` and does not exist in the project.

### Fix Applied
Replaced `Image.asset` with a `Container` + `Icon(Icons.favorite_rounded)` that does not depend on a physical asset file.

### Verification
- Welcome Screen renders without asset errors
- All 102 Flutter tests pass

## Other Potential Runtime Issues (Identified, Not Fixed)

| Issue | Severity | Status |
|-------|----------|--------|
| Raw error details in resetPassword catch block may leak exception internals | P2 | Documented — not fixed |
| Pre-existing analyzer warnings (unused variables, imports) | P2 | Documented — cosmetic only |

## Test Results

| Metric | Value |
|--------|-------|
| Tests before fix | 100 passed, 0 failed |
| Tests after fix | 102 passed, 0 failed |
| New regression tests | 2 (WelcomeScreen MediaQuery crash, WelcomeScreen buttons) |
| Crashes identified | 1 (MediaQuery in initState) |
| Crashes fixed | 1 |