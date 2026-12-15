import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/contact.dart';
import '../../services/api_client.dart';
import '../../state/contacts_state.dart';
import '../../theme/warm_copy.dart';
import '../../theme/warmth.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/glow_avatar.dart';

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

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final state = context.read<ContactsState>();
      final contact = await state.getContact(widget.contactId);
      final history = await state.getReachOuts(widget.contactId);
      setState(() {
        _contact = contact;
        _history = history;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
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
      if (!mounted) return;
      setState(() => _pulse = true);
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (mounted) setState(() => _pulse = false);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Noted. Glad you reached out.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _snooze() async {
    final days = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              title: const Text('Remind me tomorrow'),
              onTap: () => Navigator.pop(ctx, 1),
            ),
            ListTile(
              title: const Text('In three days'),
              onTap: () => Navigator.pop(ctx, 3),
            ),
            ListTile(
              title: const Text('Next week'),
              onTap: () => Navigator.pop(ctx, 7),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (days == null || !mounted) return;
    await context.read<ContactsState>().snooze(widget.contactId, days);
    await _reload();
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
                  onRefresh: _reload,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      Center(
                        child: GlowAvatar(
                          name: c!.name,
                          warmth: glowWarmthFor(
                            warmth: c.warmth,
                            homeBucket: c.homeBucket,
                          ),
                          size: 84,
                          pulse: _pulse,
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
                      if (!c.isArchived) ...[
                        FilledButton.icon(
                          onPressed: _logReachOut,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('We talked'),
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
                      Text('Times you reached out', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      if (_history.isEmpty)
                        Text(
                          'Nothing noted yet.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      else
                        ..._history.map(
                          (e) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(DateFormat.yMMMd().add_jm().format(e.contactedAt.toLocal())),
                            subtitle: e.note == null || e.note!.isEmpty ? null : Text(e.note!),
                          ),
                        ),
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
