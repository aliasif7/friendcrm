import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/contact_group.dart';
import '../../services/api_client.dart';
import '../../state/contacts_state.dart';
import '../../state/groups_state.dart';
import '../../theme/warmth.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/glow_avatar.dart';

class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  ContactGroup? _group;
  bool _loading = true;
  String? _error;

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
      final group = await context.read<GroupsState>().getGroup(widget.groupId);
      setState(() => _group = group);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logMessage() async {
    try {
      await context.read<GroupsState>().logMessage(widget.groupId);
      await context.read<ContactsState>().refreshHome();
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Noted. Glad you messaged the group.')),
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
    await context.read<GroupsState>().snooze(widget.groupId, days);
    await context.read<ContactsState>().refreshHome();
    await _reload();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this group?'),
        content: const Text(
          'People stay in Ember — only the group and its reminder go away.',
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
    await context.read<GroupsState>().deleteGroup(widget.groupId);
    await context.read<ContactsState>().refreshHome();
    if (!mounted) return;
    context.go('/contacts');
  }

  String _lastMessagedLabel(ContactGroup g) {
    final at = g.lastMessagedAt;
    if (at == null) return 'No group message noted yet';
    return 'Last messaged ${DateFormat.MMMd().format(at.toLocal())}';
  }

  @override
  Widget build(BuildContext context) {
    final g = _group;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(g?.name ?? 'Group'),
        actions: [
          if (g != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final updated = await context.push<ContactGroup>(
                  '/groups/${widget.groupId}/edit',
                );
                if (!mounted) return;
                if (updated != null) setState(() => _group = updated);
                await _reload();
              },
            ),
        ],
      ),
      body: _loading && g == null
          ? const Center(child: EmberLoader(size: 56))
          : _error != null && g == null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                    children: [
                      Center(
                        child: GlowAvatar(
                          name: g!.name,
                          warmth: glowWarmthFor(
                            warmth: g.warmth,
                            homeBucket: g.homeBucket,
                          ),
                          size: 84,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          _lastMessagedLabel(g),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (g.notes != null && g.notes!.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(g.notes!, style: theme.textTheme.bodyLarge),
                      ],
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: _logMessage,
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const Text('I messaged the group'),
                      ),
                      if (g.cadenceDays != null) ...[
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _snooze,
                          child: const Text('Remind me later'),
                        ),
                      ],
                      const SizedBox(height: 28),
                      Text(
                        'People (${g.memberCount})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (g.members.isEmpty)
                        Text(
                          'No one in this group yet. Edit to add people.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      else
                        ...g.members.map(
                          (m) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: GlowAvatar(
                              name: m.name,
                              warmth: glowWarmthFor(
                                warmth: m.warmth,
                                homeBucket: m.homeBucket,
                              ),
                              photoData: m.photoData,
                              size: 40,
                            ),
                            title: Text(m.name),
                            onTap: () => context.push('/contacts/${m.contactId}'),
                          ),
                        ),
                      const SizedBox(height: 32),
                      TextButton(
                        onPressed: _delete,
                        child: Text(
                          'Remove group',
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
