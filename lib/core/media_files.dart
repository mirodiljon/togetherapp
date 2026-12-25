/// The picture types the private storage buckets accept.
const _mimeTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'gif': 'image/gif',
  'heic': 'image/heic',
  'heif': 'image/heif',
};

/// The name and type of a new picture: `<couple>/<user>_<digits>.<ext>`, the
/// only shape the storage and table rules accept.
({String path, String contentType}) coupleMediaTarget({
  required String coupleId,
  required String userId,
  required String fileName,
  required DateTime now,
}) {
  final dot = fileName.lastIndexOf('.');
  final raw = dot == -1 ? '' : fileName.substring(dot + 1).toLowerCase();
  final ext = _mimeTypes.containsKey(raw) ? raw : 'jpg';
  return (
    path: '$coupleId/${userId}_${now.millisecondsSinceEpoch}.$ext',
    contentType: _mimeTypes[ext]!,
  );
}
