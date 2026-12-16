import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/contact.dart';
import '../../services/api_client.dart';
import '../../services/life_update.dart';
import '../../services/share_ingest.dart';
import '../../state/contacts_state.dart';

/// Confirm a LinkedIn/Instagram share → match friend → save update + profile/handle.
class ShareIngestScreen extends StatefulWidget {
  const ShareIngestScreen({super.key, this.initial});

  final SharePayload? initial;

  @override
  State<ShareIngestScreen> createState() => _ShareIngestScreenState();
}

class _ShareIngestScreenState extends State<ShareIngestScreen> {
  final _textCtrl = TextEditingController();
  Uint8List? _imageBytes;
  String? _imageMediaType;

  ShareExtract? _extract;
  List<ShareMatch> _matches = const [];
  Contact? _selected;
  String _updateType = 'other';
  final _summaryCtrl = TextEditingController();
  final _linkedinCtrl = TextEditingController();
  final _instagramCtrl = TextEditingController();
  final _personCtrl = TextEditingController();

  bool _interpreting = false;
  bool _saving = false;
  String? _error;
  bool _didAutoRun = false;
  bool _autoSaveAttempted = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      if (initial.text != null) _textCtrl.text = initial.text!;
      _imageBytes = initial.imageBytes;
      _imageMediaType = initial.imageMediaType;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _didAutoRun) return;
      if (initial != null && !initial.isEmpty) {
        _didAutoRun = true;
        _runInterpret();
      }
    });
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _summaryCtrl.dispose();
    _linkedinCtrl.dispose();
    _instagramCtrl.dispose();
    _personCtrl.dispose();
    super.dispose();
  }

  SharePayload get _payload => SharePayload(
        text: _textCtrl.text,
        imageBytes: _imageBytes,
        imageMediaType: _imageMediaType,
      );

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard is empty.')),
      );
      return;
    }
    setState(() => _textCtrl.text = text);
  }

  Future<void> _pickScreenshot() async {
    final picked = await pickShareScreenshot();
    if (picked == null || !mounted) return;
    setState(() {
      _imageBytes = picked.imageBytes;
      _imageMediaType = picked.imageMediaType;
    });
  }

  Future<void> _runInterpret() async {
    final payload = _payload;
    if (payload.isEmpty) {
      setState(() => _error = 'Paste a LinkedIn or Instagram link, or add a screenshot.');
      return;
    }
    setState(() {
      _interpreting = true;
      _error = null;
      _autoSaveAttempted = false;
    });
    try {
      final result = await context.read<ContactsState>().interpretShare(payload);
      if (!mounted) return;
      final parsed = parseLifeUpdatePaste(
        result.extract.updateSummary ?? payload.text ?? '',
      );
      final summary = result.extract.updateSummary?.trim().isNotEmpty == true
          ? result.extract.updateSummary!
          : parsed.summary;
      setState(() {
        _extract = result.extract;
        _matches = result.matches;
        _selected = result.matches.isNotEmpty ? result.matches.first.contact : null;
        _personCtrl.text = result.extract.personName ?? '';
        _summaryCtrl.text = summary;
        _linkedinCtrl.text = result.extract.linkedinUrl ?? '';
        _instagramCtrl.text = result.extract.instagramHandle ?? '';
        _updateType = parsed.updateType;
        _interpreting = false;
      });

      if (result.canAutoSave &&
          !_autoSaveAttempted &&
          result.matches.isNotEmpty &&
          summary.trim().isNotEmpty) {
        _autoSaveAttempted = true;
        await _confirm(auto: true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _interpreting = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _interpreting = false;
        _error = 'Could not read that share. Try again.';
      });
    }
  }

  Future<void> _confirm({bool auto = false}) async {
    final contact = _selected;
    final summary = _summaryCtrl.text.trim();
    if (contact == null) {
      setState(() => _error = 'Pick who this is about.');
      return;
    }
    if (summary.isEmpty) {
      setState(() => _error = 'Add a short summary of the update.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = context.read<ContactsState>();
    final linkedin = _linkedinCtrl.text.trim();
    final ig = _instagramCtrl.text.trim().replaceFirst(RegExp(r'^@'), '');
    final source = linkedin.isNotEmpty
        ? linkedin
        : (ig.isNotEmpty
            ? 'https://www.instagram.com/$ig/'
            : (_extract?.linkedinUrl ??
                (_extract?.instagramHandle != null
                    ? 'https://www.instagram.com/${_extract!.instagramHandle}/'
                    : extractSourceUrl(_textCtrl.text))));
    try {
      final result = await state.confirmShare(
        contactId: contact.id,
        summary: summary,
        updateType: _updateType,
        personName: _personCtrl.text.trim().isEmpty
            ? (_extract?.personName)
            : _personCtrl.text.trim(),
        linkedinUrl: linkedin.isEmpty ? null : linkedin,
        instagramHandle: ig.isEmpty ? null : ig,
        sourceUrl: source,
      );
      if (!mounted) return;

      if (result.duplicate) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Already logged for ${result.contact.name} — skipped a duplicate.',
            ),
          ),
        );
        context.go('/contacts/${result.contact.id}');
        return;
      }

      if (auto) {
        final eventId = result.reachOut.id;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text('Saved to ${result.contact.name}.'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await state.undoShareLifeUpdate(eventId);
                } catch (_) {
                  // Best-effort undo; ignore if already gone.
                }
              },
            ),
          ),
        );
        context.go('/contacts/${result.contact.id}');
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved ${result.contact.name}\'s update. Drafts are ready on their page.',
          ),
        ),
      );
      context.go('/contacts/${result.contact.id}');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save. Try again.';
      });
    }
  }

  Future<void> _createAndSelect() async {
    final name = _personCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Add a name to create someone new.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final linkedin = _linkedinCtrl.text.trim();
      final ig = _instagramCtrl.text.trim().replaceFirst(RegExp(r'^@'), '');
      final contact = await context.read<ContactsState>().createContact({
        'name': name,
        if (linkedin.isNotEmpty) 'linkedinUrl': linkedin,
        if (ig.isNotEmpty) 'instagramHandle': ig,
      });
      if (!mounted) return;
      setState(() {
        _selected = contact;
        _saving = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasResult = _extract != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Share to Ember'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'Drop a LinkedIn or Instagram post/screenshot. Ember matches who it is and logs the update.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _textCtrl,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Link or caption',
              hintText: 'Paste a LinkedIn or Instagram URL / caption',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _interpreting || _saving ? null : _pasteClipboard,
                icon: const Icon(Icons.content_paste_outlined),
                label: const Text('Paste'),
              ),
              OutlinedButton.icon(
                onPressed: _interpreting || _saving ? null : _pickScreenshot,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Screenshot'),
              ),
              if (_imageBytes != null)
                TextButton(
                  onPressed: _interpreting || _saving
                      ? null
                      : () => setState(() {
                            _imageBytes = null;
                            _imageMediaType = null;
                          }),
                  child: const Text('Clear photo'),
                ),
            ],
          ),
          if (_imageBytes != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: Image.memory(_imageBytes!, fit: BoxFit.cover),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _interpreting || _saving ? null : _runInterpret,
            child: _interpreting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Find who this is'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (hasResult) ...[
            const SizedBox(height: 28),
            Text('Who is this?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _personCtrl,
              decoration: const InputDecoration(
                labelText: 'Name from the share',
              ),
            ),
            const SizedBox(height: 12),
            if (_matches.isEmpty)
              Text(
                'No close match yet. Create them or pick someone below.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              ..._matches.map((m) {
                final selected = _selected?.id == m.contact.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    selected: selected,
                    selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.08),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                    title: Text(m.contact.name),
                    subtitle: Text(m.reasonLabel),
                    trailing: selected
                        ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                        : null,
                    onTap: () => setState(() => _selected = m.contact),
                  ),
                );
              }),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving ? null : _createAndSelect,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Create new person'),
            ),
            const SizedBox(height: 24),
            Text('Life update', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final type in lifeUpdateTypes)
                  ChoiceChip(
                    label: Text(lifeUpdateTypeLabel(type)),
                    selected: _updateType == type,
                    onSelected: (_) => setState(() => _updateType = type),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _summaryCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Summary',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _linkedinCtrl,
              decoration: const InputDecoration(
                labelText: 'LinkedIn profile URL',
                hintText: 'Optional — saved for next LinkedIn share',
              ),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _instagramCtrl,
              decoration: const InputDecoration(
                labelText: 'Instagram handle',
                hintText: 'username without @ — saved on their profile',
                prefixText: '@',
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving || _interpreting ? null : () => _confirm(),
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save update'),
            ),
            const SizedBox(height: 8),
            Text(
              'This logs a life update only. It does not count as a hello. '
              'Ember remembers LinkedIn URLs and Instagram handles you confirm.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
