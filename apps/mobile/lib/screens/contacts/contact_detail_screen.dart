import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/contact.dart';
import '../../services/api_client.dart';
import '../../services/contact_photo_picker.dart';
import '../../services/life_update.dart';
import '../../services/reach_out_texts.dart';
import '../../services/sms_launcher.dart';
import '../../state/contacts_state.dart';
import '../../theme/warm_copy.dart';
import '../../theme/warmth.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/glow_avatar.dart';
import '../../widgets/life_update_sheet.dart';
import '../../widgets/life_updates_section.dart';
import '../../widgets/reach_out_chart.dart';
import '../../widgets/reach_out_text_sheet.dart';
import '../../widgets/snooze_sheet.dart';

class ContactDetailScreen extends StatefulWidget {
  const ContactDetailScreen({super.key, required this.contactId});

  final String contactId;

  @override
  State<ContactDetailScreen> createState() => _ContactDetailScreenState();
}

class _ContactDetailScreenState extends State<ContactDetailScreen> {
  Contact? _contact;
  List<ReachOutEvent> _history = [];
  bool _loading = true;
  String? _error;
  bool _pulse = false;
  bool _savingPhoto = false;
  bool _preparingMessage = false;
  final _photoPicker = ContactPhotoPicker();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final state = context.read<ContactsState>();
      final contact = await state.getContact(widget.contactId);
      final history = await state.getReachOuts(widget.contactId);
      if (!mounted) return;
      setState(() {
        _contact = contact;
        _history = history;
        if (!quiet) _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        if (!quiet) _loading = false;
      });
    }
  }

  Future<void> _pulseAvatar() async {
    if (!mounted) return;
    setState(() => _pulse = true);
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _pulse = false);
    });
  }

  ReachOutEvent? _latestLifeUpdate() {
    ReachOutEvent? latest;
    for (final event in _history) {
      if (!event.isLifeUpdate) continue;
      if (latest == null || event.contactedAt.isAfter(latest.contactedAt)) {
        latest = event;
      }
    }
    return latest;
  }

  /// Opens Messages with suggested texts, then logs a hello so cadence resets.
  ///
  /// When this person has a life update, suggestions are tied to it (new job,
  /// promotion, etc.) via API drafts with on-device templates as fallback.
  Future<void> _sendMessage() async {
    final contact = _contact;
    if (contact == null || _preparingMessage) return;

    final contacts = context.read<ContactsState>();
    List<ReachOutTextOption>? options;
    String? title;
    String? subtitle;

    final latestUpdate = _latestLifeUpdate();
    if (latestUpdate != null) {
      final parsed = parsedLifeUpdateFromEvent(latestUpdate);
      options = buildLifeUpdateTexts(contact, parsed);
      title =
          'Text about their ${lifeUpdateTypeLabel(parsed.updateType).toLowerCase()}';
      final summary = parsed.summary.trim();
      subtitle = summary.isNotEmpty
          ? 'Based on: $summary'
          : 'Suggestions tied to their latest update.';

      setState(() => _preparingMessage = true);
      try {
        final drafts = await contacts.fetchMessageDrafts(
          widget.contactId,
          summary: summary.isNotEmpty
              ? summary
              : lifeUpdateTypeLabel(parsed.updateType),
          updateType: parsed.updateType,
          company: parsed.company,
          role: parsed.role,
          years: parsed.years,
        );
        if (drafts.options.isNotEmpty) {
          options = drafts.options;
        }
      } catch (_) {
        // Keep local templates when the API is unavailable.
      } finally {
        if (mounted) setState(() => _preparingMessage = false);
      }
    }

    if (!mounted) return;
    final result = await showReachOutTextSheet(
      context,
      contact: contact,
      options: options,
      title: title,
      subtitle: subtitle,
    );
    if (!mounted) return;
    if (result.action == ReachOutTextAction.dismissed) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await contacts.logReachOut(
        widget.contactId,
        note: result.body?.trim().isNotEmpty == true ? result.body!.trim() : null,
      );
      await _reload();
      await _pulseAvatar();
      if (!mounted) return;
      if (result.action == ReachOutTextAction.sent &&
          result.smsOutcome == SmsLaunchOutcome.copiedNoPhone) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Text copied. Add a phone for ${contact.name} anytime. '
              'Next hello nudge is reset to their cadence.',
            ),
          ),
        );
      } else if (result.action == ReachOutTextAction.sent) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Messages opened for ${contact.name}. '
              'Noted that hello — next nudge follows their cadence.',
            ),
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Noted. You reached out to ${contact.name}. '
              'Next nudge follows their cadence.',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _logReachOut() async {
    final note = await showDialog<String?>(
      context: context,
      builder: (ctx) => const _ReachOutNoteDialog(),
    );
    if (note == null || !mounted) return;
    final contacts = context.read<ContactsState>();
    try {
      await contacts.logReachOut(
        widget.contactId,
        note: note.isEmpty ? null : note,
      );
      await _reload();
      await _pulseAvatar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Noted. Glad you reached out. Next nudge follows their cadence.'),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _snooze() async {
    final days = await showSnoozeSheet(context);
    if (days == null || !mounted) return;
    try {
      await context.read<ContactsState>().snooze(widget.contactId, days);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Okay. I\'ll nudge you ${snoozeLabel(days)}.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addLifeUpdate() async {
    final contact = _contact;
    if (contact == null) return;
    final draft = await showLifeUpdateSheet(context, contact: contact);
    if (draft == null || !mounted) return;

    final contacts = context.read<ContactsState>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      await contacts.addLifeUpdate(
        widget.contactId,
        summary: draft.summary,
        updateType: draft.updateType,
        sourceUrl: draft.sourceUrl,
      );
      await _reload(quiet: true);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Update saved on their timeline.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save that update. $e')),
      );
    }
  }

  Future<void> _archiveToggle() async {
    final c = _contact!;
    final contacts = context.read<ContactsState>();
    if (c.isArchived) {
      await contacts.restore(widget.contactId);
    } else {
      await contacts.archive(widget.contactId);
    }
    await _reload();
  }

  Future<void> _pickOrClearPhoto() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            if (_contact?.photoData != null)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;

    setState(() => _savingPhoto = true);
    try {
      if (action == 'remove') {
        final updated = await context.read<ContactsState>().updateContact(
              widget.contactId,
              {'photoData': null},
            );
        if (!mounted) return;
        setState(() => _contact = updated);
        return;
      }

      final source =
          action == 'camera' ? ImageSource.camera : ImageSource.gallery;
      final encoded = await _photoPicker.pick(source: source, context: context);
      if (encoded == null || !mounted) return;

      final updated = await context.read<ContactsState>().updateContact(
            widget.contactId,
            {'photoData': encoded},
          );
      if (!mounted) return;
      setState(() => _contact = updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this person?'),
        content: const Text(
          'This removes them and the notes you have kept. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Remove',
              style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<ContactsState>().deleteContact(widget.contactId);
    if (!mounted) return;
    context.go('/contacts');
  }

  @override
  Widget build(BuildContext context) {
    final c = _contact;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(c?.name ?? 'Someone'),
        actions: [
          if (c != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                // Edit is a nested route; this State stays mounted underneath.
                // Reload after return so cadenceDays / chips are not stale.
                final updated = await context.push<Contact>(
                  '/contacts/${widget.contactId}/edit',
                );
                if (!mounted) return;
                if (updated != null) {
                  setState(() => _contact = updated);
                }
                await _reload();
              },
            ),
        ],
      ),
      body: _loading && c == null
          ? const Center(child: EmberLoader(size: 56))
          : _error != null && c == null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: () => _reload(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      Center(
                        child: GestureDetector(
                          onTap: _savingPhoto ? null : _pickOrClearPhoto,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              GlowAvatar(
                                name: c!.name,
                                warmth: glowWarmthFor(
                                  warmth: c.warmth,
                                  homeBucket: c.homeBucket,
                                ),
                                photoData: c.photoData,
                                size: 84,
                                pulse: _pulse,
                              ),
                              if (_savingPhoto)
                                const Positioned.fill(
                                  child: Center(child: EmberLoader(size: 28)),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: theme.colorScheme.surface,
                                    border: Border.all(
                                      color: theme.colorScheme.outlineVariant,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.photo_camera_outlined,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: _savingPhoto ? null : _pickOrClearPhoto,
                          child: Text(
                            c.photoData == null ? 'Add a photo' : 'Change photo',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(c.name, style: theme.textTheme.headlineSmall),
                      ),
                      const SizedBox(height: 4),
                      Center(
                        child: Text(
                          lastTalkedNote(c),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: Text(
                          suggestedNudge(c),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (c.howYouKnowThem?.isNotEmpty == true) ...[
                        Text('How you know them', style: theme.textTheme.labelLarge),
                        const SizedBox(height: 4),
                        Text(c.howYouKnowThem!, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 16),
                      ],
                      if (c.notes?.isNotEmpty == true) ...[
                        Text('Notes', style: theme.textTheme.labelLarge),
                        const SizedBox(height: 4),
                        Text(c.notes!, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 16),
                      ],
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _chip(warmthLabel(c)),
                          if (c.cadenceDays != null) _chip('Every ${c.cadenceDays} days'),
                          if (c.preferredChannel != null) _chip(c.preferredChannel!),
                          if (c.instagramHandle?.isNotEmpty == true)
                            _chip('@${c.instagramHandle}'),
                          if (c.linkedinUrl?.isNotEmpty == true) _chip('LinkedIn'),
                          if (c.lastContactedAt != null)
                            _chip(
                              'Last ${DateFormat.yMMMd().format(c.lastContactedAt!.toLocal())}',
                            ),
                          if (c.nextDueAt != null)
                            _chip(
                              'Next ${DateFormat.yMMMd().format(c.nextDueAt!.toLocal())}',
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      LifeUpdatesSection(
                        events: _history,
                        onAdd: _addLifeUpdate,
                        canAdd: !c.isArchived,
                      ),
                      const SizedBox(height: 20),
                      if (!c.isArchived) ...[
                        FilledButton.icon(
                          onPressed: _preparingMessage ? null : _sendMessage,
                          icon: _preparingMessage
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.sms_outlined),
                          label: Text(
                            _preparingMessage
                                ? 'Writing drafts…'
                                : 'Send a message',
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _logReachOut,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('We already talked'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: c.cadenceDays == null ? null : _snooze,
                          child: const Text('Remind me later'),
                        ),
                      ],
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _archiveToggle,
                        child: Text(c.isArchived ? 'Bring them back' : 'Move to archive'),
                      ),
                      TextButton(
                        onPressed: _delete,
                        child: Text(
                          'Remove this person',
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Hellos and reminders', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      ReachOutChart(events: _history),
                    ],
                  ),
                ),
    );
  }

  Widget _chip(String label) {
    return Chip(label: Text(label));
  }
}

class _ReachOutNoteDialog extends StatefulWidget {
  const _ReachOutNoteDialog();

  @override
  State<_ReachOutNoteDialog> createState() => _ReachOutNoteDialogState();
}

class _ReachOutNoteDialogState extends State<_ReachOutNoteDialog> {
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('We talked'),
      content: TextField(
        controller: _noteCtrl,
        decoration: const InputDecoration(
          labelText: 'A note, if you like',
        ),
        maxLines: 3,
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _noteCtrl.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
