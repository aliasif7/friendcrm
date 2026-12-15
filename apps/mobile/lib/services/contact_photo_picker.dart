import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../screens/contacts/contact_photo_crop_screen.dart';

/// Picks, crops, and compresses a contact photo for API storage as base64.
class ContactPhotoPicker {
  ContactPhotoPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Max base64 length accepted by the API (~180KB binary).
  static const int maxBase64Length = 240000;

  /// Opens gallery/camera, then a crop screen. Returns base64 JPEG, or null if
  /// the user cancels at either step.
  Future<String?> pick({
    required ImageSource source,
    required BuildContext context,
  }) async {
    if (kIsWeb) return null;

    final file = await _picker.pickImage(
      source: source,
      // Keep enough resolution for a good crop; compress happens after crop.
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 92,
    );
    if (file == null) return null;
    if (!context.mounted) return null;

    final bytes = await file.readAsBytes();
    if (!context.mounted) return null;

    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ContactPhotoCropScreen(imageBytes: Uint8List.fromList(bytes)),
      ),
    );
  }

  /// Encodes already-cropped JPEG bytes (tests / alternate paths).
  static String encodeJpegBase64(Uint8List jpegBytes) {
    final encoded = base64Encode(jpegBytes);
    if (encoded.length > maxBase64Length) {
      throw StateError('That photo is still a bit large. Try a simpler image.');
    }
    return encoded;
  }
}
