# Phase 8 Environment Setup — Together V2

## Environment Inventory

| Item | Version | Status | Notes |
|------|---------|--------|-------|
| Windows | 10.0.28000.1575 | Available | — |
| WSL1 feature | Disabled | Not available | Requires administrator to enable |
| WSL2 | Not installed | Not available | Requires WSL2 kernel + Linux distro |
| Docker Desktop | Not installed | Installation timed out | Manual install required |
| Docker Engine | Not available | Not available | Depends on Docker Desktop |
| Supabase CLI | v3.0.0 | Available | Requires Docker for supabase start |
| Node.js | v26.13.0 | Available | — |
| PostgreSQL client | 18.6 | Available | No server running |
| Flutter SDK | 3.47.9 | Available | Stable channel |
| Dart SDK | 3.13.7 | Available | Bundled with Flutter |
| Android SDK | Unknown | Not verified | — |

## Docker Desktop Installation

**Status: Installation attempted but timed out**

The winget install Docker.DockerDesktop command was initiated but timed out after 120 seconds. Docker Desktop is a large download (~500MB) and requires user interaction during installation (WSL2 backend selection, Hyper-V configuration, etc.).

### Manual Installation Steps

1. Download Docker Desktop for Windows from https://www.docker.com/products/docker-desktop/
2. Run the installer as administrator
3. During installation, select WSL2 backend (recommended) or Hyper-V backend
4. Complete installation and sign in to Docker Hub (optional)
5. Restart if prompted
6. Verify installation: docker --version and docker info

### WSL2 Prerequisites (if using WSL2 backend)

1. Enable WSL: dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart
2. Enable Virtual Machine Platform: dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart
3. Restart computer
4. Install WSL2 kernel update from https://aka.ms/wsl2kernel
5. Set WSL2 as default: wsl --set-default-version 2
6. Install a Linux distribution from Microsoft Store (e.g., Ubuntu)

## Supabase Local Instance

**Status: Cannot start (Docker not installed)**

Once Docker is installed:

1. Open PowerShell in %USERPROFILE%\Documents/togetherapp
2. Run supabase start to initialize local Supabase instance
3. Run supabase status to verify all services are healthy
4. Apply migrations: supabase db reset or apply migration files manually
5. Create synthetic test accounts via Supabase Auth or direct database inserts

### Supabase CLI Commands

| Command | Purpose |
|---------|---------|
| supabase --version | Check CLI version |
| supabase start | Start local Supabase stack |
| supabase status | Check service health |
| supabase stop | Stop local Supabase stack |
| supabase db reset | Reset local database (apply migrations) |

## Missing Files

| File | Referenced By | Status |
|------|---------------|--------|
| supabase/seed.sql | supabase/config.toml (sql_paths) | Missing — not found in repository |

## Network Requirements

- Docker Desktop download: ~500MB
- Supabase Docker images: ~2GB total
- Supabase Auth, Realtime, Storage services require outbound internet
