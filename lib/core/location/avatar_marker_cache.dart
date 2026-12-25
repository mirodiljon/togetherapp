import "dart:async";
import "dart:typed_data";
import "package:google_maps_flutter/google_maps_flutter.dart";
import "package:supabase_flutter/supabase_flutter.dart";

class AvatarMarkerCache {
  AvatarMarkerCache._();

  static final Map<String, BitmapDescriptor> _cache = {};

  static Future<BitmapDescriptor> getMarker({
    required SupabaseClient client,
    required String userId,
    required String? avatarPath,
    required bool isOwn,
  }) async {
    final cacheKey = "$userId-$isOwn";
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    BitmapDescriptor marker;
    if (avatarPath != null && avatarPath.isNotEmpty) {
      try {
        final List<int> data = await client.storage.from("avatars").download(avatarPath);
        marker = BitmapDescriptor.bytes(Uint8List.fromList(data));
      } catch (_) {
        marker = isOwn
            ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)
            : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRose);
      }
    } else {
      marker = isOwn
          ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)
          : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRose);
    }

    _cache[cacheKey] = marker;
    return marker;
  }

  static void clearCache() => _cache.clear();
}
