# TOGETHER V1 — Security Remediation Final Verification

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Scope:** Google Maps API key exposure remediation + signing configuration verification  

---

## Executive Summary

Brief overall status: PARTIALLY REMEDIATED — Documentation cleanup complete; keystore missing and API key placeholder blocks release build  

---

## 1. Documentation Cleanup — REMEDIATED

### Files Scanned and Redacted

| File | Key Occurrences Found | Replacements Made | Lines | Status |
|------|----------------------|-------------------|-------|--------|
| `docs/integration_test_plan.md` | 2 | 2 | 24, 35 | REMEDIATED |
| `docs/continue/backend_contract_consistency.md` | 1 | 1 | 101 | REMEDIATED |
| `docs/TOGETHER_GOOGLE_MAPS_VERIFICATION.md` | 5 | 5 | 21, 102, 103, 106, 186 | REMEDIATED |

### Verification
- Grep for `AIzaSy` pattern across all tracked files: **zero matches remaining**
- All exposed key values replaced with `[REDACTED]`
- Source code (Dart, Android, web) never contained hardcoded keys — they use `String.fromEnvironment` / manifest placeholders
- `web/index.html` uses `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` (safe placeholder, not a real key)

### Owner Action Required
- Rotate the exposed Google Maps API key in Google Cloud Console if it was ever valid, since it existed in tracked history before redaction
- The key value itself cannot be removed from Git history without history rewriting (which was not performed per constraints)

---

## 2. Keystore Recovery — BLOCKED

### Search Results

| Search Location | Pattern | Result |
|-----------------|---------|--------|
| `android/**/*.jks` | upload keystore | NOT FOUND |
| `android/**/*.keystore` | keystore files | NOT FOUND |
| Project root `**/*.jks` | any JKS | NOT FOUND |

### key.properties Inspection (without displaying passwords)

- File: `android/key.properties` — EXISTS
- Contents (structure only): `keyAlias=together-upload`, `storeFile=together-upload-key.jks`, passwords configured
- Git-ignored: yes (`.gitignore` line 10)

### Keystore Status

- Keystore file `together-upload-key.jks` referenced by key.properties is **not present** in the working directory
- Cannot verify alias `together-upload` without the keystore file
- Cannot verify SHA-256 fingerprint against previously documented fingerprint (`6bf241de0fdc7280e00d9d289dbe1a0eda3a91fb887d7d7141c3cbca7fcc830e`) without the keystore
- Fingerprint cannot be independently re-derived

### Result: BLOCKED

### Owner Actions Required
1. Locate `android/together-upload-key.jks` (may be in backups, CI artifacts, or another worktree)
2. If found, verify alias `together-upload` and SHA-256 fingerprint
3. If not found, generate a new upload keystore and update `key.properties` accordingly
4. **Do not** modify release signing to use debug credentials

---

## 3. Maps Configuration — BLOCKED

### local.properties Inspection (without exposing values)

- File: `android/local.properties` — EXISTS and readable
- Contains `GOOGLE_MAPS_API_KEY` property
- Value: `YOUR_API_KEY_HERE` — this is a **placeholder**, not a valid API key
- Non-empty as string: YES, but not a functional key

### Configuration Wiring (all correct)

| Component | File | Status |
|-----------|------|--------|
| Manifest metadata | `android/app/src/main/AndroidManifest.xml:15-17` | PASS — `com.google.android.geo.API_KEY` = `${GOOGLE_MAPS_API_KEY}` |
| Manifest placeholder injection | `android/app/build.gradle.kts:32-33` | PASS — reads from local.properties, default `""` |
| pubspec dependency | `pubspec.yaml:45` | PASS — `google_maps_flutter: ^2.19.0` |
| Dart import | `lib/location_screen.dart:7` | PASS — imports `google_maps_flutter` |
| Dart env var | `lib/core/supabase_config.dart:11` | PASS — `String.fromEnvironment('GOOGLE_MAPS_API_KEY')` |
| Web placeholder | `web/index.html:22` | PASS — `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` |
| local.properties gitignored | `.gitignore:23` | PASS — `android/local.properties` ignored |

### Result: BLOCKED — valid API key not configured

### Owner Action Required
1. Obtain a rotated Google Maps Android API key from Google Cloud Console
2. Replace `YOUR_API_KEY_HERE` in `android/local.properties` with the real key
3. **Do not commit local.properties** (it is gitignored)
4. Enable Maps SDK for Android in Google Cloud Console
5. Restrict API key to package `com.example.together` with the release keystore SHA-1 fingerprint (once keystore is recovered)

---

## 4. Git Security

### Tracked Files (Current State)

- Grep for `AIzaSy` across all tracked files: **zero matches** — no exposed key values remain in current tracked files
- `web/index.html`: uses safe placeholder `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` — no actual key
- Source code (lib/, android/): uses environment variables and manifest placeholders — no hardcoded keys

### Git History

- **NOT CHECKED** — `bash` tool unavailable in this environment; cannot run `git log -S 'AIzaSy'` or `git log -p --all`
- The exposed key existed in tracked files before redaction and therefore exists in Git history
- **Cannot rewrite history** per constraints

### Owner Actions Required
1. Rotate the Google Maps API key in Google Cloud Console (assume the old key was compromised via Git history)
2. Consider using `git filter-repo` or BFG Repo-Cleaner to remove the key from history (outside scope of this task, requires separate authorization)
3. Do NOT force-push without coordinator approval

---

## 5. Unresolved Blockers

| # | Blocker | Severity | Owner Action |
|---|---------|----------|--------------|
| 1 | `together-upload-key.jks` not found | Critical | Locate or regenerate upload keystore; verify alias + fingerprint |
| 2 | `GOOGLE_MAPS_API_KEY` is placeholder in `local.properties` | Critical | Enter rotated API key locally (do not commit) |
| 3 | Exposed key exists in Git history | High | Rotate API key in Google Cloud Console; consider history cleanup |
| 4 | Git history not checked (bash unavailable) | Medium | Run `git log -S 'AIzaSy'` in an environment with bash access |

---

## 6. Recommendations

| Priority | Action |
|----------|--------|
| Critical | Rotate Google Maps API key in Google Cloud Console (assume compromise) |
| Critical | Replace `YOUR_API_KEY_HERE` in `android/local.properties` with rotated key |
| Critical | Locate `together-upload-key.jks` for release signing and fingerprint verification |
| High | Check Git history for key exposure (`git log -S 'AIzaSy'`) |
| High | Restrict API key to package `com.example.together` with release keystore SHA-1 fingerprint |
| Medium | Verify SHA-256 fingerprint matches prior documentation once keystore recovered |

---

## Conclusion

Documentation cleanup is complete — zero exposed key values remain in tracked files. However, two critical blockers remain: the upload keystore is missing and no valid Maps API key is configured. The app cannot be built for release or tested with Maps functionality until these are resolved.

**Overall result: PARTIALLY REMEDIATED — BLOCKED on keystore recovery and API key configuration.**

**Do not claim release readiness.**
