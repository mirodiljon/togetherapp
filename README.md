# Together 💜

A private mobile application for two connected people.

Together is a Flutter-based application designed to bring two close people together through private communication, shared memories, and consent-based live location sharing.

## Project Information

- **Project:** Together
- **Platform:** Android first
- **Framework:** Flutter
- **Language:** Dart
- **Backend:** Supabase
- **Database:** PostgreSQL
- **Authentication:** Supabase Auth
- **Realtime:** Supabase Realtime
- **Storage:** Supabase Storage
- **Interface language:** Uzbek
- **Theme:** Light and Dark
- **Initial Budget:** $0

## Core Features

- Email and password authentication
- Two-person pairing with invitation codes
- Private realtime chat
- Message delivery and read receipts
- Online / Offline presence
- Shared diary
- Private image sharing
- Consent-based live location sharing
- Realtime pair map with stale-location indicators and a persistent Android sharing notification
- Push notifications
- Uzbek-language interface with persistent Light/Dark mode
- Back navigation between the main app sections

## Design

- Primary color: `#8B78D6`
- Light background: `#F8F7FC`
- Dark background: `#14131B`
- Light surface: `#FFFFFF`
- Dark surface: `#211F2B`
- Font: Inter
- Design style: Soft Lavender

## Privacy and Security

- Supabase Row Level Security (RLS)
- Secure authentication
- No plaintext password storage
- No service-role keys in the mobile application
- Explicit consent for location sharing
- Independent location sharing controls
- No hidden tracking
- Background location is only enabled after the user grants Android's "Allow all the time" permission
- Sharing can be stopped in the app or from its persistent notification
- Locations older than two minutes are shown as stale, not live
- Location updates may pause if the device is offline, powered off, force-stops the app, or revokes permission

## Location Sharing Setup

Apply both `supabase/migrations/20261104220400_location_sharing.sql` and
`supabase/migrations/20261104220500_temporary_pair_disconnect.sql` to the
Supabase project before testing location sharing or pair disconnection. The
location migration limits reads to the active pair and exposes validated
functions for users to start, update, and stop their own shared location. A
location is published immediately when sharing starts. Android continues in a
visible foreground service; web location sharing runs only while the page is
open and permission remains granted.

The map uses Google Maps. Create a Google Maps Platform project, enable **Maps
SDK for Android** and **Maps JavaScript API**, and create API keys restricted to
the app's Android package/signing certificate and the web site's allowed
referrers.

- Android: add `GOOGLE_MAPS_API_KEY=your-key` to `android/local.properties`.
- Web: replace `YOUR_GOOGLE_MAPS_API_KEY` in `web/index.html` and run with
  `--dart-define=GOOGLE_MAPS_API_KEY=your-key` so the app can show a setup
  warning if the key is missing.

Google requires a billing account for Maps Platform. Dynamic Maps currently
includes a monthly free usage cap, but usage beyond the cap can be charged.
Set a budget and usage alerts, restrict the keys, and check Google's current
pricing before enabling it. The app builds without a key, but Google Maps tiles
will not render until the platform key and API are configured.

To run on a tablet, use `flutter run -d <device-id>` after enabling USB
debugging. To run in Chrome, use
`flutter run -d chrome --dart-define=GOOGLE_MAPS_API_KEY=your-key`. Web
geolocation requires a secure HTTPS origin or localhost.

Temporary pair disconnection requires both users to approve separately. A
pending approval expires after 30 days; either user can cancel or decline it.

Shared memories use a private Supabase Storage bucket. Run the existing
`docs/supabase_memories_schema.sql` setup script, then apply
`supabase/migrations/20261104220600_private_memory_storage.sql` to restrict
uploads, reads, and deletes to the active couple. The migration converts
previous public image URLs to private storage paths; the app then requests
short-lived signed URLs for display.

## Development Status

**Status:** In Development

**Target:** Android MVP

**Test Users:** 2

**Budget:** $0

## Getting Started

Install Flutter dependencies:

```bash
flutter pub get
```

Run the application:

```bash
flutter run
```

Run tests:

```bash
flutter test
```

## Development Principles

- Work step by step.
- Preserve existing functionality.
- Test each feature before proceeding.
- Prioritize privacy and security.
- Avoid paid services without approval.
- Keep the code maintainable and efficient.

---

**Together — Closer, Wherever You Are. 💜**