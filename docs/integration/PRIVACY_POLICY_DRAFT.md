# Privacy Policy — Together (Draft)

**Effective Date:** [To be determined]
**Last Updated:** [To be determined]

## 1. Introduction

Together ("we", "us", "our") is a Flutter mobile application that helps couples stay connected. This Privacy Policy explains what information we collect, how we use it, and with whom we share it.

## 2. Information We Collect

### 2.1 Account Information
- Email address (used for authentication via Supabase Auth)
- Display name (optional, stored in your profile)
- Profile photo (optional, stored in Supabase Storage private bucket)
- Emoji status (optional)

### 2.2 Relationship Data
- Couple membership (you and one partner)
- Pairing invitation codes (6-character alphanumeric, 10-minute expiry)
- Pairing requests (sender, receiver, status: pending/approved/rejected)

### 2.3 Chat and Media
- Text messages (stored in Supabase, encrypted in transit)
- Media attachments (images/videos, stored in Supabase Storage private buckets)
- Message read status and timestamps

### 2.4 Memories
- Photo memories (stored in Supabase Storage private bucket)
- Captions and memory dates
- Favorite status

### 2.5 Location Data
- GPS coordinates (latitude/longitude) — shared only with your partner, only when you explicitly enable location sharing
- Last seen timestamp
- Location sharing can be stopped at any time by either partner

### 2.6 Diary Entries
- Shared diary entries (title, body, entry date)
- Author information

### 2.7 Technical Data
- Device information (for push notifications, if enabled)
- App usage analytics (anonymous, aggregate)
- Crash reports (anonymous)

## 3. How We Use Your Information

- To authenticate your account and manage sessions
- To enable pairing with your partner
- To deliver messages, media, and notifications between partners
- To display partner location on a map (only when you explicitly enable sharing)
- To store and display memories and diary entries
- To provide customer support and improve the app

## 4. Information Sharing

### 4.1 With Your Partner
When you are paired, your partner can see:
- Your profile (display name, emoji status, profile photo)
- Your online/offline presence
- Your location (only when you explicitly enable sharing)
- Messages and media you send in the couple chat
- Memories and diary entries you share

### 4.2 With Third Parties
- **Supabase**: Authentication, database, storage, and realtime services. Data is processed according to Supabase's privacy policy.
- **OpenStreetMap**: The pictures of the map. While the map is open, OpenStreetMap's server receives your IP address and which area of the map is shown. It does not receive your name, your account or your partner's position.
- **Android / Google Play services**: Finding your phone's position.
- We do NOT sell your personal data to third parties.

## 5. Data Storage and Security

- All data is stored in Supabase (PostgreSQL) with Row Level Security (RLS) enabled
- Data is encrypted in transit (HTTPS/TLS)
- Storage buckets are private (not publicly accessible)
- Access is restricted to you and your partner through RLS policies
- Authentication uses Supabase Auth (industry-standard secure authentication)

## 6. Your Rights

- **Access**: You can view your profile and account data at any time
- **Correction**: You can update your display name, bio, phone number, and emoji status
- **Deletion**: You can request account deletion, which removes your profile and associated data
- **Location sharing**: You can stop sharing your location at any time
- **Pairing**: You can disconnect from your partner at any time

## 7. Children's Privacy

Together is not intended for users under 13 years of age. We do not knowingly collect personal information from children.

## 8. International Data Transfers

Data may be processed and stored in the United States or other countries where Supabase operates. By using Together, you consent to such transfers.

## 9. Changes to This Policy

We may update this Privacy Policy from time to time. We will notify you of material changes through the app or via email.

## 10. Contact

For privacy-related questions, contact us at [email to be determined].

---

**Draft Status:** This Privacy Policy is a draft for review. It has not been reviewed by legal counsel and should not be considered legally compliant until reviewed and approved.
