import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'localization.dart';

/// A photo the person chose, already made small enough to send.
class NewPhoto {
  const NewPhoto(this.bytes, this.name);

  final Uint8List bytes;
  final String name;
}

typedef PhotoPicker = Future<NewPhoto?> Function(
  BuildContext context, {
  required double maxSize,
  required int quality,
});

/// Asks "gallery or camera", then returns the photo. Null when the person
/// changed their mind, or when it did not open (they are told why).
Future<NewPhoto?> pickPhotoFromPhone(
  BuildContext context, {
  required double maxSize,
  required int quality,
}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(
              tr(sheet, uz: 'Galereyadan tanlash', en: 'From the gallery'),
            ),
            onTap: () => Navigator.pop(sheet, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(tr(sheet, uz: 'Rasmga olish', en: 'Take a photo')),
            onTap: () => Navigator.pop(sheet, ImageSource.camera),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (source == null) return null;
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: maxSize,
      maxHeight: maxSize,
      imageQuality: quality,
    );
    if (file == null) return null;
    return NewPhoto(await file.readAsBytes(), file.name);
  } catch (error) {
    debugPrint('Choosing a photo failed: $error');
    if (!context.mounted) return null;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            source == ImageSource.camera
                ? tr(
                    context,
                    uz:
                        'Kamera ochilmadi. Telefon sozlamalarida ruxsatni '
                        'tekshiring.',
                    en:
                        'The camera did not open. Check its permission in the '
                        'phone settings.',
                  )
                : tr(
                    context,
                    uz: 'Rasm ochilmadi. Boshqasini tanlab ko‘ring.',
                    en: 'The photo did not open. Try another one.',
                  ),
          ),
        ),
      );
    return null;
  }
}
