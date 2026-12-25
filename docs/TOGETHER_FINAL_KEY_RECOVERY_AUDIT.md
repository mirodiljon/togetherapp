# TOGETHER V1 — Final Key Recovery & Git Security Audit

**Date:** 2026-11-26  
**Branch:** `feature/v2-adaptive-glass`  
**Commit:** `d5c4dfd`  
**Scope:** Upload keystore recovery, Git history security audit, Maps configuration verification, release signing status  

---

## Executive Summary

One-line verdict: BLOCKED — upload keystore not found, Git history audit not runnable in this environment, Maps API key remains placeholder, release signing blocked.

---

## 1. Keystore Search — BLOCKED — OWNER BACKUP REQUIRED

### Search Locations

| Location | Pattern Searched | Result |
|----------|-----------------|--------|
| `%USERPROFILE%\Documents\togetherapp` | `**/*.jks`, `**/*.keystore` | NOT FOUND |
| `%USERPROFILE%\Documents` | `**/*.jks`, `**/*.keystore`, `**/*together-upload*` | NOT FOUND |
| `%USERPROFILE%` | `**/*.jks`, `**/*.keystore`, `**/*together-upload*` | NOT FOUND |
| `%USERPROFILE%\Desktop` | `**/*.jks` | NOT FOUND |
| `%USERPROFILE%\Downloads` | `**/*.jks` | NOT FOUND |
| `%USERPROFILE%\OneDrive\*` | `**/*.jks` | DIRECTORY NOT FOUND |
| Project backup subdirectories | `**/backup*/**/*.jks`, `**/*backup*.jks` | NOT FOUND |

### key.properties Inspection (no passwords printed)

- File: `android/key.properties` — EXISTS
- Structure (no secret values): `keyAlias=together-upload`, `storeFile=together-upload-key.jks`
- Git-ignored: yes (`.gitignore` line 10)

### Candidate Keystore Findings

- No candidate keystore files found in any searched location.
- Cannot verify alias `together-upload` — no keystore to inspect.
- Cannot compute SHA-256 certificate fingerprint — no keystore to inspect.
- Prior documented fingerprint `6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E` cannot be verified or compared.

### Result: BLOCKED — OWNER BACKUP REQUIRED

### Owner Actions Required
1. Locate `android/together-upload-key.jks` from backups, CI artifacts, or another worktree/machine.
2. If found, verify alias `together-upload` exists and compute SHA-256 fingerprint; compare against `6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E`.
3. **Do not** generate a new keystore (per constraints).
4. **Do not** fall back to debug signing for release builds.

---

## 2. Git History Security Audit — NOT RUN

### Limitation

- `bash` tool is unavailable in this environment; `git log`, `git log -S`, `git log -p --all` cannot be executed.
- `.git` directory exists and is intact, but cannot be parsed without the git CLI.
- Git history audit could not be performed.

### Current Tracked Files State (verified)

| File | Exposed Key in Current Version | Status |
|------|-------------------------------|--------|
| `docs/integration_test_plan.md` | No — redacted to `[REDACTED]` | REMEDIATED |
| `docs/continue/backend_contract_consistency.md` | No — redacted to `[REDACTED]` | REMEDIATED |
| `docs/TOGETHER_GOOGLE_MAPS_VERIFICATION.md` | No — redacted to `[REDACTED]` | REMEDIATED |

### Git History Status

- **NOT CHECKED** — The exposed key existed in tracked files before redaction and therefore exists in Git history.
- Cannot determine which commit hashes contain affected files without `git log`.
- **Cannot rewrite history** (per constraints).
- **Cannot force-push** (per constraints).

### Owner Actions Required
1. Run `git log -S 'AIzaSy' --all --oneline` in an environment with bash/git access to identify affected commits.
2. Run `git log --all --oneline -- docs/integration_test_plan.md docs/continue/backend_contract_consistency.md docs/TOGETHER_GOOGLE_MAPS_VERIFICATION.md` to see file history.
3. Rotate the Google Maps API key in Google Cloud Console (assume the key was compromised via Git history).
4. Consider history cleanup (`git filter-repo` or BFG Repo-Cleaner) as a separate, explicitly approved operation.
5. Do NOT force-push without coordinator approval.

### Recommendation

API key rotation is the primary security remediation. History cleanup is secondary and requires explicit approval.

---

## 3. Maps Configuration Verification

### local.properties Inspection (contents not printed)

- File: `android/local.properties` — EXISTS and readable
- Contains `GOOGLE_MAPS_API_KEY` property
- Value status: **PLACEHOLDER** (`YOUR_API_KEY_HERE` — not a valid API key)
- Result: **BLOCKED** — valid API key not configured

### Configuration Wiring Verification

| Component | File | Line(s) | Status |
|-----------|------|---------|--------|
| Manifest metadata | `android/app/src/main/AndroidManifest.xml` | 15-17 | PASS — `com.google.android.geo.API_KEY` = `${GOOGLE_MAPS_API_KEY}` |
| Manifest placeholder injection | `android/app/build.gradle.kts` | 32-33 | PASS — reads from local.properties, default `""` |
| pubspec dependency | `pubspec.yaml` | 45 | PASS — `google_maps_flutter: ^2.19.0` |
| Dart import | `lib/location_screen.dart` | 7 | PASS — imports `google_maps_flutter` |
| Dart env var | `lib/core/supabase_config.dart` | 11 | PASS — `String.fromEnvironment('GOOGLE_MAPS_API_KEY')` |
| Web placeholder | `web/index.html` | 22 | PASS — `__GOOGLE_MAPS_API_KEY_PLACEHOLDER__` |
| local.properties gitignored | `.gitignore` | 23 | PASS — `android/local.properties` ignored |

### Source Code Hardcoded Key Check

- Dart source (`lib/`): No hardcoded API keys — uses `String.fromEnvironment`
- Android source (`android/`): No hardcoded API keys — uses manifest placeholder
- Web source (`web/`): Uses safe placeholder, not a real key
- Tracked documentation: All exposed keys redacted

### Result: BLOCKED — placeholder API key; owner must enter rotated key locally

### Owner Actions Required
1. Obtain a rotated Google Maps Android API key from Google Cloud Console.
2. Replace `YOUR_API_KEY_HERE` in `android/local.properties` with the real key.
3. **Do not commit local.properties** (it is gitignored).
4. Enable Maps SDK for Android in Google Cloud Console.
5. Restrict API key to package `com.example.together` with release keystore SHA-1 fingerprint (once keystore recovered).

---

## 4. Release Signing Configuration — BLOCKED

### Configuration Files

| File | Status |
|------|--------|
| `android/key.properties` | EXISTS — alias=`together-upload`, storeFile=`together-upload-key.jks`, passwords configured |
| `android/app/build.gradle.kts` | PASS — release signing config complete, throws `GradleException` if misconfigured |

### Keystore File Status

- Referenced keystore: `android/together-upload-key.jks`
- File existence: **NOT FOUND** in working directory
- Release signing: **BLOCKED** — Gradle will throw `GradleException` ("keystore file not found") when building release

### Signing Configuration Integrity

- Release build type correctly configured with `signingConfigs.create("release")`
- All required properties present in key.properties (alias, storeFile, storePassword, keyPassword)
- No fallback to debug signing (per constraints)
- **Cannot perform release build** without the keystore file

### Result: BLOCKED — keystore file missing

---

## 5. Unresolved Blockers

| # | Blocker | Severity | Status | Owner Action |
|---|---------|----------|--------|--------------|
| 1 | `together-upload-key.jks` not found | Critical | BLOCKED | Locate from backups/CI/another machine; verify alias + fingerprint |
| 2 | `GOOGLE_MAPS_API_KEY` is placeholder in `local.properties` | Critical | BLOCKED | Enter rotated API key locally (do not commit) |
| 3 | Exposed key exists in Git history | High | NOT RUN | Rotate API key in Google Cloud Console; run `git log -S` to find affected commits |
| 4 | Git history not auditable (no bash) | Medium | NOT RUN | Run `git log -S 'AIzaSy'` in bash-enabled environment |

---

## 6. Recommendations

| Priority | Action |
|----------|--------|
| Critical | Rotate Google Maps API key in Google Cloud Console (assume compromise via Git history) |
| Critical | Replace placeholder in `android/local.properties` with rotated key |
| Critical | Locate `together-upload-key.jks` for release signing and fingerprint verification |
| High | Check Git history for key exposure (`git log -S 'AIzaSy'`) |
| High | Restrict API key to package `com.example.together` with release keystore SHA-1 fingerprint |
| Medium | Verify SHA-256 fingerprint matches `6BF241DE0FDC7280E00D9D289DBE1A0EDA3A91FB887D7D7141C3CBCA7FCC830E` once keystore recovered |

---

## Conclusion

Documentation cleanup is complete — zero exposed key values remain in current tracked files. However, four blockers remain:

1. Upload keystore `together-upload-key.jks` not found anywhere searched → release signing BLOCKED
2. Maps API key is placeholder in `local.properties` → Maps functionality BLOCKED
3. Exposed key exists in Git history (unverified due to no bash access) → security risk requires key rotation
4. Git history audit could not be performed without bash/git CLI

**Overall verdict: BLOCKED** — Do not claim release readiness. All four blockers require owner action before any release can be built or signed.
