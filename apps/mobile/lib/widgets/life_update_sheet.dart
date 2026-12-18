import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/contact.dart';
import '../services/api_client.dart';
import '../services/life_update.dart';
import '../services/share_ingest.dart';
import '../state/contacts_state.dart';

/// Result of the "Add an update" sheet before save.
class LifeUpdateDraft {
  const LifeUpdateDraft({
    required this.parsed,
    required this.summary,
    required this.updateType,
    this.sourceUrl,
    this.imageData,
  });

  final ParsedLifeUpdate parsed;
  final String summary;
  final String updateType;
  final String? sourceUrl;
  /// Base64 JPEG for an attached screenshot/photo (no data-URI prefix).
  final String? imageData;
}

/// Paste, type, or attach a photo for [contact]. Returns null if dismissed.
Future<LifeUpdateDraft?> showLifeUpdateSheet(
  BuildContext context, {
  required Contact contact,
}) {
  return showModalBottomSheet<LifeUpdateDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _LifeUpdateSheet(contact: contact),
  );
}

class _LifeUpdateSheet extends StatefulWidget {
  const _LifeUpdateSheet({required this.contact});

  final Contact contact;

  @override
  State<_LifeUpdateSheet> createState() => _LifeUpdateSheetState();
}

class _LifeUpdateSheetState extends State<_LifeUpdateSheet> {
  final _paste = TextEditingController();
  final _summary = TextEditingController();
  ParsedLifeUpdate _parsed = parseLifeUpdatePaste('');
  String _type = 'other';
  bool _summaryIsAuto = true;
  Uint8List? _imageBytes;
  bool _readingPhoto = false;

  @override
  void initState() {
    super.initState();
    _summary.text = _parsed.summary;
    _paste.addListener(_syncFromPaste);
  }

  void _syncFromPaste() {
    final next = parseLifeUpdatePaste(_paste.text);
    final summary = next.summary;
    final shouldFillSummary = _summaryIsAuto;
    setState(() {
      _parsed = next;
      _type = next.updateType;
    });
    // Avoid mutating another TextEditingController inside setState / a
    // sibling controller listener (can assert / crash on iOS Simulator).
    if (shouldFillSummary && _summary.text != summary) {
      _summary.value = TextEditingValue(
        text: summary,
        selection: TextSelection.collapsed(offset: summary.length),
      );
    }
  }

  @override
  void dispose() {
    _paste.removeListener(_syncFromPaste);
    _paste.dispose();
    _summary.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked = await pickShareScreenshot();
    if (picked?.imageBytes == null || !mounted) return;
    setState(() => _imageBytes = picked!.imageBytes);
  }

  Future<void> _suggestFromPhoto() async {
    final bytes = _imageBytes;
    if (bytes == null || bytes.isEmpty || _readingPhoto) return;
    setState(() => _readingPhoto = true);
    try {
      final result = await context.read<ContactsState>().interpretShare(
            SharePayload(
              text: _paste.text.trim().isEmpty ? null : _paste.text,
              imageBytes: bytes,
              imageMediaType: 'image/jpeg',
            ),
          );
      if (!mounted) return;
      final suggested = result.extract.updateSummary?.trim() ?? '';
      final parsed = parseLifeUpdatePaste(
        suggested.isNotEmpty ? suggested : _paste.text,
      );
      setState(() {
        _type = parsed.updateType;
        _parsed = parsed;
        _summaryIsAuto = true;
        _readingPhoto = false;
      });
      if (suggested.isNotEmpty) {
        _summary.value = TextEditingValue(
          text: suggested,
          selection: TextSelection.collapsed(offset: suggested.length),
        );
      } else if (_summaryIsAuto && parsed.summary.isNotEmpty) {
        _summary.value = TextEditingValue(
          text: parsed.summary,
          selection: TextSelection.collapsed(offset: parsed.summary.length),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _readingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _readingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read that photo. Try again.')),
      );
    }
  }

  void _save() {
    final summary = _summary.text.trim();
    if (summary.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final source = _parsed.sourceUrl ?? extractSourceUrl(_paste.text);
    final bytes = _imageBytes;
    Navigator.of(context).pop(
      LifeUpdateDraft(
        parsed: ParsedLifeUpdate(
          updateType: _type,
          summary: summary,
          sourceUrl: source,
          company: _parsed.company,
          role: _parsed.role,
          years: _parsed.years,
        ),
        summary: summary,
        updateType: _type,
        sourceUrl: source,
        imageData: bytes == null || bytes.isEmpty ? null : base64Encode(bytes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final name = widget.contact.name;
    final canSave = _summary.text.trim().isNotEmpty && !_readingPhoto;
    final hasPhoto = _imageBytes != null;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add an update for $name',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Career news, a trip, or anything else — paste text, or attach a '
                'screenshot/photo from their post.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _paste,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Paste or type the update',
                  alignLabelWithHint: true,
                  hintText: 'Jordan started a new position as PM at Stripe',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _readingPhoto ? null : _pickPhoto,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(hasPhoto ? 'Change photo' : 'Add photo'),
                  ),
                  if (hasPhoto)
                    TextButton(
                      onPressed: _readingPhoto
                          ? null
                          : () => setState(() => _imageBytes = null),
                      child: const Text('Clear photo'),
                    ),
                  if (hasPhoto)
                    OutlinedButton.icon(
                      onPressed: _readingPhoto ? null : _suggestFromPhoto,
                      icon: _readingPhoto
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_outlined),
                      label: Text(
                        _readingPhoto ? 'Reading…' : 'Suggest from photo',
                      ),
                    ),
                ],
              ),
              if (hasPhoto) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: Image.memory(_imageBytes!, fit: BoxFit.cover),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text('What kind of news?', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in lifeUpdateTypes)
                    ChoiceChip(
                      label: Text(lifeUpdateTypeLabel(type)),
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _summary,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'One-line summary',
                ),
                onChanged: (_) {
                  _summaryIsAuto = false;
                  setState(() {});
                },
              ),
              if (_parsed.sourceUrl != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Link noted',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: canSave ? _save : null,
                child: const Text('Save update'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
