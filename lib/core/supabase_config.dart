const bool isStaging = bool.fromEnvironment('STAGING', defaultValue: false);

const String supabaseUrl = isStaging
    ? 'https://txwkalakavvfaxmndfwe.supabase.co'
    : 'https://nthwhpkeoexepzcvvlki.supabase.co';

const String supabaseKey = isStaging
    ? String.fromEnvironment('STAGING_SUPABASE_KEY')
    : String.fromEnvironment('PRODUCTION_SUPABASE_KEY');

const String googleMapsApiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');
