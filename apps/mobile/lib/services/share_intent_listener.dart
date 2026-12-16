import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:share_handler/share_handler.dart';

import 'share_ingest.dart';

/// Opens Share-to-Ember from the system Share sheet or `friendcrm://share`.
class ShareIntentListener {
  ShareIntentListener({required this.onShare});

  final void Function(SharePayload payload) onShare;

  StreamSubscription<SharedMedia>? _mediaSub;
  StreamSubscription<Uri>? _linkSub;
  final _appLinks = AppLinks();
  bool _started = false;

  Future<void> start() async {
    if (_started || kIsWeb) return;
    _started = true;

    try {
      final initial = await ShareHandler.instance.getInitialSharedMedia();
      if (initial != null) {
        _emitShared(initial);
        await ShareHandler.instance.resetInitialSharedMedia();
      }
    } catch (e) {
      debugPrint('Share handler initial media failed: $e');
    }

    _mediaSub = ShareHandler.instance.sharedMediaStream.listen(
      (media) {
        _emitShared(media);
        unawaited(ShareHandler.instance.resetInitialSharedMedia());
      },
      onError: (Object e) => debugPrint('Share handler stream failed: $e'),
    );

    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) _handleUri(initialUri);
    } catch (e) {
      debugPrint('App link initial failed: $e');
    }

    _linkSub = _appLinks.uriLinkStream.listen(
      _handleUri,
      onError: (Object e) => debugPrint('App link stream failed: $e'),
    );
  }

  void dispose() {
    _mediaSub?.cancel();
    _linkSub?.cancel();
  }

  void _emitShared(SharedMedia media) {
    final texts = <String>[];
    final content = media.content?.trim();
    if (content != null && content.isNotEmpty) texts.add(content);

    Uint8List? bytes;
    final attachments = media.attachments ?? const <SharedAttachment?>[];
    for (final attachment in attachments) {
      if (attachment == null) continue;
      if (attachment.type != SharedAttachmentType.image) continue;
      try {
        final raw = File(attachment.path).readAsBytesSync();
        bytes = compressShareImage(raw);
        break;
      } catch (e) {
        debugPrint('Share image read failed: $e');
      }
    }

    final payload = SharePayload(
      text: texts.isEmpty ? null : texts.join('\n'),
      imageBytes: bytes,
      imageMediaType: bytes == null ? null : 'image/jpeg',
    );
    if (!payload.isEmpty) onShare(payload);
  }

  void _handleUri(Uri uri) {
    final isShareScheme =
        uri.scheme == 'friendcrm' && (uri.host == 'share' || uri.path == '/share');
    if (!isShareScheme) return;
    final text = uri.queryParameters['text'] ?? uri.queryParameters['url'];
    final payload = SharePayload(text: text);
    if (!payload.isEmpty) onShare(payload);
  }
}
