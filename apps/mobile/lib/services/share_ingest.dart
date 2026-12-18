import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../models/contact.dart';

/// Payload from Share sheet, deep link, paste, or photo picker.
class SharePayload {
  const SharePayload({
    this.text,
    this.imageBytes,
    this.imageMediaType,
    this.contactName,
  });

  final String? text;
  final Uint8List? imageBytes;
  final String? imageMediaType;
  /// When set, vision models write the summary about this person.
  final String? contactName;

  bool get isEmpty =>
      (text == null || text!.trim().isEmpty) && imageBytes == null;
}

class ShareExtract {
  const ShareExtract({
    this.personName,
    this.updateSummary,
    this.linkedinUrl,
    this.instagramHandle,
    this.platform = 'unknown',
    this.confidence = 'low',
  });

  final String? personName;
  final String? updateSummary;
  final String? linkedinUrl;
  final String? instagramHandle;
  final String platform;
  final String confidence;

  factory ShareExtract.fromJson(Map<String, dynamic> json) {
    return ShareExtract(
      personName: json['personName'] as String?,
      updateSummary: json['updateSummary'] as String?,
      linkedinUrl: json['linkedinUrl'] as String?,
      instagramHandle: json['instagramHandle'] as String?,
      platform: json['platform'] as String? ?? 'unknown',
      confidence: json['confidence'] as String? ?? 'low',
    );
  }
}

class ShareMatch {
  const ShareMatch({
    required this.contact,
    required this.score,
    required this.reason,
  });

  final Contact contact;
  final double score;
  final String reason;

  factory ShareMatch.fromJson(Map<String, dynamic> json) {
    return ShareMatch(
      contact: Contact.fromJson(json['contact'] as Map<String, dynamic>),
      score: (json['score'] as num?)?.toDouble() ?? 0,
      reason: json['reason'] as String? ?? 'fuzzy_name',
    );
  }

  String get reasonLabel {
    switch (reason) {
      case 'linkedin_url':
        return 'Matched LinkedIn profile';
      case 'instagram_handle':
        return 'Matched Instagram handle';
      case 'learned_alias':
        return 'Remembered from a past share';
      case 'exact_name':
        return 'Exact name match';
      case 'nickname_name':
        return 'Name / nickname match';
      default:
        return 'Name looks close';
    }
  }
}

class ShareInterpretResult {
  const ShareInterpretResult({
    required this.extract,
    required this.matches,
    this.canAutoSave = false,
  });

  final ShareExtract extract;
  final List<ShareMatch> matches;
  final bool canAutoSave;
}

class ShareConfirmResult {
  const ShareConfirmResult({
    required this.reachOut,
    required this.contact,
    required this.duplicate,
  });

  final ReachOutEvent reachOut;
  final Contact contact;
  final bool duplicate;
}

/// Ranked contacts whose name or Instagram handle matches [query].
/// Empty / whitespace query → [].
List<Contact> contactsMatchingNameQuery(String query, List<Contact> contacts) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final handleQ = q.startsWith('@') ? q.substring(1) : q;
  final scored = <({Contact contact, int rank})>[];
  for (final c in contacts) {
    final name = c.name.toLowerCase();
    final handle = (c.instagramHandle ?? '').toLowerCase();
    int? rank;
    if (name == q) {
      rank = 0;
    } else if (name.startsWith(q)) {
      rank = 1;
    } else if (name.split(RegExp(r'\s+')).any((part) => part.startsWith(q))) {
      rank = 2;
    } else if (name.contains(q)) {
      rank = 3;
    } else if (handle.isNotEmpty &&
        (handle == handleQ || handle.startsWith(handleQ))) {
      rank = 4;
    }
    if (rank != null) scored.add((contact: c, rank: rank));
  }
  scored.sort((a, b) {
    final byRank = a.rank.compareTo(b.rank);
    if (byRank != 0) return byRank;
    return a.contact.name.toLowerCase().compareTo(b.contact.name.toLowerCase());
  });
  return scored.map((e) => e.contact).take(12).toList();
}

Uint8List compressShareImage(Uint8List raw, {int maxWidth = 1280, int quality = 72}) {
  final decoded = img.decodeImage(raw);
  if (decoded == null) return raw;
  final resized = decoded.width > maxWidth
      ? img.copyResize(decoded, width: maxWidth)
      : decoded;
  return Uint8List.fromList(img.encodeJpg(resized, quality: quality));
}

Future<SharePayload?> pickShareScreenshot({ImagePicker? picker}) async {
  final imagePicker = picker ?? ImagePicker();
  final file = await imagePicker.pickImage(
    source: ImageSource.gallery,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 85,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final compressed = compressShareImage(Uint8List.fromList(bytes));
  return SharePayload(imageBytes: compressed, imageMediaType: 'image/jpeg');
}

Map<String, dynamic> shareInterpretBody(SharePayload payload) {
  final body = <String, dynamic>{};
  final text = payload.text?.trim();
  if (text != null && text.isNotEmpty) body['text'] = text;
  final bytes = payload.imageBytes;
  if (bytes != null && bytes.isNotEmpty) {
    body['imageBase64'] = base64Encode(bytes);
    body['imageMediaType'] = payload.imageMediaType ?? 'image/jpeg';
  }
  final contactName = payload.contactName?.trim();
  if (contactName != null && contactName.isNotEmpty) {
    body['contactName'] = contactName;
  }
  return body;
}
