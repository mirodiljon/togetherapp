const bool isStaging = bool.fromEnvironment('STAGING', defaultValue: false);

/// Set with `--dart-define=SUPABASE_URL=...` when the database moves to another
/// server. The key of that server goes in the same place as before.
const String _otherServer = String.fromEnvironment('SUPABASE_URL');

const String supabaseUrl = _otherServer != ''
    ? _otherServer
    : isStaging
    ? 'https://txwkalakavvfaxmndfwe.supabase.co'
    : 'https://nthwhpkeoexepzcvvlki.supabase.co';

const String supabaseKey = isStaging
    ? String.fromEnvironment('STAGING_SUPABASE_KEY')
    : String.fromEnvironment('PRODUCTION_SUPABASE_KEY');

/// Where the pieces of the map come from. OpenStreetMap's own server needs no
/// key and no account; its rules are kept in `location_map.dart`.
const String mapTileUrl = String.fromEnvironment(
  'MAP_TILE_URL',
  defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
);
