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
  bool _filledFromPhoto = false;
  int _photoReadGen = 0;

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

  String _userNote() {
    final paste = _paste.text.trim();
    if (paste.isNotEmpty) return paste;
    final summary = _summary.text.trim();
    if (!isPlaceholderLifeUpdateSummary(summary)) return summary;
    return '';
  }

  Future<void> _pickPhoto() async {
    final picked = await pickShareScreenshot();
    if (picked?.imageBytes == null || !mounted) return;
    final keepUserNote = _userNote().isNotEmpty;
    setState(() {
      _imageBytes = picked!.imageBytes;
      _filledFromPhoto = false;
      // A typed comment stays the source of truth. A blank update can be filled from the photo.
      if (!keepUserNote) _summaryIsAuto = true;
    });
    await _inferFromPhoto();
  }

  void _applyPhotoSuggestion(String suggested) {
    final userNote = _userNote();
    final chosen = preferredLifeUpdateText(
      userText: userNote,
      suggested: suggested,
    );
    final keptUserNote = userNote.isNotEmpty && chosen == userNote;
    final parsed = parseLifeUpdatePaste(chosen);
    final shouldFillSummary =
        !keptUserNote && (_summaryIsAuto || _summary.text.trim().isEmpty);
    if (_paste.text.trim().isEmpty && !keptUserNote) {
      _paste.removeListener(_syncFromPaste);
      _paste.value = TextEditingValue(
        text: chosen,
        selection: TextSelection.collapsed(offset: chosen.length),
      );
      _paste.addListener(_syncFromPaste);
    }
    setState(() {
      _parsed = parsed;
      _type = parsed.updateType;
      _summaryIsAuto = shouldFillSummary ? true : _summaryIsAuto;
      _readingPhoto = false;
      _filledFromPhoto = shouldFillSummary;
    });
    if (shouldFillSummary) {
      final summary = parsed.summary.isNotEmpty ? parsed.summary : chosen;
      _summary.value = TextEditingValue(
        text: summary,
        selection: TextSelection.collapsed(offset: summary.length),
      );
    } else if (keptUserNote && isPlaceholderLifeUpdateSummary(_summary.text)) {
      final summary = parsed.summary.isNotEmpty ? parsed.summary : chosen;
      _summary.value = TextEditingValue(
        text: summary,
        selection: TextSelection.collapsed(offset: summary.length),
      );
    }
  }

  Future<void> _inferFromPhoto() async {
    final bytes = _imageBytes;
    if (bytes == null || bytes.isEmpty) return;
    final gen = ++_photoReadGen;
    setState(() => _readingPhoto = true);
    try {
      final result = await context.read<ContactsState>().interpretShare(
            SharePayload(
              text: _userNote().isEmpty ? null : _userNote(),
              imageBytes: bytes,
              imageMediaType: 'image/jpeg',
              contactName: widget.contact.name,
            ),
          );
      if (!mounted || gen != _photoReadGen) return;
      final suggested = result.extract.updateSummary?.trim() ?? '';
      if (suggested.isNotEmpty) {
        _applyPhotoSuggestion(suggested);
        return;
      }
      final parsed = parseLifeUpdatePaste(_paste.text);
      setState(() {
        _readingPhoto = false;
        _filledFromPhoto = false;
        if (_summaryIsAuto && parsed.summary.isNotEmpty) {
          _type = parsed.updateType;
          _parsed = parsed;
        }
      });
      if (_summaryIsAuto && parsed.summary.isNotEmpty && _summary.text != parsed.summary) {
        _summary.value = TextEditingValue(
          text: parsed.summary,
          selection: TextSelection.collapsed(offset: parsed.summary.length),
        );
      } else if (_summary.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not read that photo. Add a short summary yourself.'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted || gen != _photoReadGen) return;
      setState(() => _readingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted || gen != _photoReadGen) return;
      setState(() => _readingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read that photo. Try again.')),
      );
    }
  }

  void _save() {
    var summary = _summary.text.trim();
    var updateType = _type;
    var parsed = _parsed;
    final paste = _paste.text.trim();
    if (isPlaceholderLifeUpdateSummary(summary) && paste.isNotEmpty) {
      parsed = parseLifeUpdatePaste(paste);
      summary = parsed.summary;
      updateType = parsed.updateType;
    }
    if (summary.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final source = parsed.sourceUrl ?? extractSourceUrl(_paste.text);
    final bytes = _imageBytes;
    Navigator.of(context).pop(
      LifeUpdateDraft(
        parsed: ParsedLifeUpdate(
          updateType: updateType,
          summary: summary,
          sourceUrl: source,
          company: parsed.company,
          role: parsed.role,
          years: parsed.years,
        ),
        summary: summary,
        updateType: updateType,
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
                'photo. Ember reads the photo and fills in the update so you can edit it.',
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
                          : () => setState(() {
                                _imageBytes = null;
                                _filledFromPhoto = false;
                                _photoReadGen++;
                                _readingPhoto = false;
                              }),
                      child: const Text('Clear photo'),
                    ),
                  if (hasPhoto)
                    OutlinedButton.icon(
                      onPressed: _readingPhoto ? null : _inferFromPhoto,
                      icon: _readingPhoto
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_outlined),
                      label: Text(
                        _readingPhoto ? 'Reading…' : 'Read photo again',
                      ),
                    ),
                ],
              ),
              if (_readingPhoto) ...[
                const SizedBox(height: 8),
                Text(
                  'Reading the photo and filling in the update…',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else if (_filledFromPhoto) ...[
                const SizedBox(height: 8),
                Text(
                  'Filled from the photo. Edit anything that looks off.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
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
                  setState(() => _filledFromPhoto = false);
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
