import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// A round photo (or the first letter of the name) with a coloured ring, small
/// enough for a map pin.
Future<BitmapDescriptor> avatarMarker({
  required String name,
  required Color ring,
  required double pixelRatio,
  ImageProvider<Object>? photo,
}) async {
  const size = 48.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(pixelRatio);
  const center = Offset(size / 2, size / 2);
  const inner = size / 2 - 4;

  canvas
    ..drawCircle(center, size / 2, Paint()..color = ring)
    ..drawCircle(center, inner + 1, Paint()..color = Colors.white);
  final image = photo == null ? null : await _load(photo);
  if (image != null) {
    final box = Rect.fromCircle(center: center, radius: inner);
    canvas.clipPath(Path()..addOval(box));
    paintImage(canvas: canvas, rect: box, image: image, fit: BoxFit.cover);
  } else {
    final letter = name.trim().isEmpty
        ? '♥'
        : name.trim().characters.first.toUpperCase();
    final text = TextPainter(
      text: TextSpan(
        text: letter,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: ring,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }

  final pixels = (size * pixelRatio).ceil();
  final picture = recorder.endRecording();
  final drawn = await picture.toImage(pixels, pixels);
  picture.dispose();
  final data = await drawn.toByteData(format: ui.ImageByteFormat.png);
  drawn.dispose();
  image?.dispose();
  return BitmapDescriptor.bytes(
    data!.buffer.asUint8List(),
    width: size,
    height: size,
  );
}

Future<ui.Image?> _load(ImageProvider<Object> provider) async {
  final stream = provider.resolve(ImageConfiguration.empty);
  final done = Completer<ui.Image?>();
  final listener = ImageStreamListener(
    (info, _) {
      if (!done.isCompleted) done.complete(info.image.clone());
      info.dispose();
    },
    onError: (_, _) {
      if (!done.isCompleted) done.complete(null);
    },
  );
  stream.addListener(listener);
  try {
    return await done.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => null,
    );
  } finally {
    stream.removeListener(listener);
  }
}
