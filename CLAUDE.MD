# Together — Project Instructions

## Project overview
Build Together, a private mobile app for exactly two connected people (a couple or two close people).

## Platform and technology
- First platform: Android.
- Framework: Flutter (Dart).
- Backend: Supabase (Auth, PostgreSQL, Realtime, Storage).
- First target: a working MVP for two test users.
- Initial budget: $0. Prefer free services, but clearly explain any limits or possible costs.

## Design
- Design style: Soft Lavender.
- Primary color: #8B78D6
- Light background: #F8F7FC
- Dark background: #14131B
- Light surface: #FFFFFF
- Dark surface: #211F2B
- Font: Inter.
- Support Light and Dark themes.
- Languages: Uzbek and English.
- Make the interface simple, modern and easy to use.

## Main features
1. Email and password registration/login.
2. Pairing through an invitation code.
3. Both people must consent before pairing.
4. Exactly two active members per pair.
5. Private realtime chat.
6. Message delivery and read receipts.
7. Important messages.
8. Shared diary.
9. Private image sharing.
10. Realtime location sharing.
11. Notifications.

## Privacy and safety
- Never allow one person to secretly track the other.
- Location sharing must be visible and explicitly enabled by the person sharing it.
- Show a persistent Android notification while background location sharing is active.
- Each person must be able to stop their own location sharing at any time.
- Clearly mark old or unavailable locations as stale, never as LIVE.
- Do not promise location updates when the phone is off, force-stopped, offline or permissions are revoked.
- Pair disconnection requires separate authenticated approval from both people.
- Never store passwords in plain text.
- Never put Supabase service-role keys in the mobile app.
- Use Supabase Row Level Security for private data.
- Never bypass Android permissions or privacy controls.

## Development rules
- Work step by step.
- Explain each step in simple Uzbek.
- Do not make large changes without explaining them first.
- Ask before adding paid services.
- Prefer reliable, secure and maintainable solutions.
- Test each feature before moving to the next.
- Keep the app usable on devices with limited memory.
- Do not assume a feature works until it has been tested.

## Current status
- Windows 11 computer.
- 8 GB RAM.
- Git and VS Code installed.
- Flutter SDK not installed yet because of slow internet.
- Android Studio not installed yet.
- Claude Code VS Code extension installed.
- Claude Pro not purchased yet.
- Together project folder created.