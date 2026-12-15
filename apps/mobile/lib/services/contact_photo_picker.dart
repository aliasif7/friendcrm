import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Picks and compresses a contact photo for API storage as base64.
class ContactPhotoPicker {
  ContactPhotoPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Max base64 length accepted by the API (~180KB binary).
  static const int maxBase64Length = 240000;

  Future<String?> pick({required ImageSource source}) async {
    if (kIsWeb) return null;

    final file = await _picker.pickImage(
      source: source,
      maxWidth: 384,
      maxHeight: 384,
      imageQuality: 65,
    );
    if (file == null) return null;

    final encoded = base64Encode(await file.readAsBytes());
    if (encoded.length > maxBase64Length) {
      throw StateError('That photo is still a bit large. Try a simpler image.');
    }
    return encoded;
  }
}
