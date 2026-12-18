import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/contact.dart';
import '../../models/contact_group.dart';
import '../../services/api_client.dart';
import '../../state/contacts_state.dart';
import '../../theme/ember_theme.dart';
import '../../theme/warm_copy.dart';
import '../../services/reach_out_texts.dart';
import '../../services/sms_launcher.dart';
import '../../widgets/contact_tile.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/ember_mark.dart';
import '../../widgets/group_tile.dart';
import '../../widgets/reach_out_text_sheet.dart';
import '../../widgets/snooze_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _preparingReachOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ContactsState>().refreshHome();
    });
  }

  Future<void> _quickReachedOut(Contact contact) async {
    if (_preparingReachOut) return;
    setState(() => _preparingReachOut = true);
    List<ReachOutTextOption>? options;
    try {
      options = await showDialog<List<ReachOutTextOption>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ReachOutDraftWait(contactId: contact.id),
      );
    } finally {
      if (mounted) setState(() => _preparingReachOut = false);
    }
    if (!mounted) return;
    final result = await showReachOutTextSheet(
      context,
      contact: contact,
      options: options,
    );
    if (!mounted) return;
    if (result.action == ReachOutTextAction.dismissed) return;

    final contacts = context.read<ContactsState>();
    try {
      await contacts.logReachOut(contact.id);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (result.action == ReachOutTextAction.sent &&
          result.smsOutcome == SmsLaunchOutcome.copiedNoPhone) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Text copied. Add a phone for ${contact.name} anytime, or paste it into Messages.',
            ),
          ),
        );
      } else if (result.action == ReachOutTextAction.sent) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Messages opened for ${contact.name}. Noted that check-in.'),
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(content: Text('Noted. You reached out to ${contact.name}.')),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _quickSnooze(Contact contact) async {
    if (contact.cadenceDays == null) return;
    final days = await showSnoozeSheet(context, cadenceDays: contact.cadenceDays);
    if (days == null || !mounted) return;
    try {
      await context.read<ContactsState>().snooze(contact.id, days);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Okay — I\'ll nudge you about ${contact.name} ${snoozeLabel(days)}.'),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _showAddSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    'Bring someone closer',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.person_add_alt_1_outlined),
                  title: const Text('Add manually'),
                  subtitle: const Text('Type a name and a few notes'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/contacts/new');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.import_contacts_outlined),
                  title: const Text('From contacts'),
                  subtitle: const Text('Choose people from your phone book'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/contacts/import');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.ios_share_outlined),
                  title: const Text('From a social share'),
                  subtitle: const Text('LinkedIn or Instagram — paste or screenshot'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/share');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.groups_outlined),
                  title: const Text('New group'),
                  subtitle: const Text('A circle to message on a cadence'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/groups/new');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ContactsState>();
    final home = state.home;
    final bucketsEmpty = home.bucketsEmpty;
    final noContactsYet = bucketsEmpty && !home.hasAnyContacts;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    final reachOut = home.reachOut;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            EmberMark(size: 28),
            SizedBox(width: 10),
            Text('Ember'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddSheet,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add someone'),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0.10),
              Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0),
            ],
            stops: const [0, 0.32],
          ),
        ),
        child: RefreshIndicator(
          onRefresh: () => context.read<ContactsState>().refreshHome(),
          child: state.loadingHome && bucketsEmpty && state.error == null
              ? ListView(
                  children: const [
                    SizedBox(height: 120),
                    Center(child: EmberLoader(size: 56)),
                  ],
                )
              : state.error != null && bucketsEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        const SizedBox(height: 48),
                        Text(
                          'Home could not load just now',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          state.error!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () => context.read<ContactsState>().refreshHome(),
                          child: const Text('Try again'),
                        ),
                      ],
                    )
                  : noContactsYet
                      ? ListView(
                          padding: const EdgeInsets.all(24),
                          children: [
                            const SizedBox(height: 36),
                            const Center(child: EmberMark(size: 88)),
                            const SizedBox(height: 20),
                            Text(
                              'Who would you like to keep close?',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Add friends, old friends, and people you are glad to know. Ember will keep a quiet note of when you last talked.',
                              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: _showAddSheet,
                              child: const Text('Add someone'),
                            ),
                          ],
                        )
                      : ListView(
                          children: [
                            if (reachOut.isNotEmpty) ...[
                              _Section(
                                title: homeSectionTitle('reach_out'),
                                contacts: reachOut,
                                pulseId: state,
                                showQuickActions: true,
                                onReachedOut: _quickReachedOut,
                                onSnooze: _quickSnooze,
                              ),
                            ],
                            if (home.dueGroups.isNotEmpty)
                              _GroupSection(
                                title: homeSectionTitle('groups'),
                                groups: home.dueGroups,
                              ),
                            if (home.upcoming.isNotEmpty)
                              _Section(
                                title: homeSectionTitle('upcoming'),
                                contacts: home.upcoming,
                                pulseId: state,
                                trailingFor: (c) => timeUntilReachOut(c),
                              ),
                            if (home.upcomingGroups.isNotEmpty)
                              _GroupSection(
                                title: 'Groups coming up',
                                groups: home.upcomingGroups,
                              ),
                            if (home.warm.isNotEmpty)
                              _Section(
                                title: homeSectionTitle('warm'),
                                contacts: home.warm,
                                pulseId: state,
                              ),
                            const SizedBox(height: 88),
                          ],
                        ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.contacts,
    required this.pulseId,
    this.trailingFor,
    this.showQuickActions = false,
    this.onReachedOut,
    this.onSnooze,
  });

  final String title;
  final List<Contact> contacts;
  final ContactsState pulseId;
  final String Function(Contact)? trailingFor;
  final bool showQuickActions;
  final Future<void> Function(Contact)? onReachedOut;
  final Future<void> Function(Contact)? onSnooze;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 16, 4),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
        ...contacts.map(
          (c) => ContactTile(
            contact: c,
            pulse: pulseId.recentlyLogged(c.id),
            trailingLabel: trailingFor?.call(c),
            onTap: () => context.push('/contacts/${c.id}'),
            onReachedOut: showQuickActions && onReachedOut != null
                ? () => onReachedOut!(c)
                : null,
            onSnooze: showQuickActions &&
                    onSnooze != null &&
                    c.cadenceDays != null
                ? () => onSnooze!(c)
                : null,
          ),
        ),
      ],
    );
  }
}

class _GroupSection extends StatelessWidget {
  const _GroupSection({
    required this.title,
    required this.groups,
  });

  final String title;
  final List<ContactGroup> groups;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 16, 4),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
        ...groups.map(
          (g) => GroupTile(
            group: g,
            onTap: () => context.push('/groups/${g.id}'),
          ),
        ),
      ],
    );
  }
}

/// Waits for reach-out drafts, then closes with whatever the API returned.
class _ReachOutDraftWait extends StatefulWidget {
  const _ReachOutDraftWait({required this.contactId});

  final String contactId;

  @override
  State<_ReachOutDraftWait> createState() => _ReachOutDraftWaitState();
}

class _ReachOutDraftWaitState extends State<_ReachOutDraftWait> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    List<ReachOutTextOption>? options;
    try {
      final drafts =
          await context.read<ContactsState>().fetchReachOutDrafts(widget.contactId);
      if (drafts.options.isNotEmpty) options = drafts.options;
    } catch (_) {
      // The sheet falls back to on-device templates.
    }
    if (!mounted) return;
    Navigator.of(context).pop(options);
  }

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: EmberLoader(size: 56, label: 'Writing a few texts…'),
    );
  }
}
