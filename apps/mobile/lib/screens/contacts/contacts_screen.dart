import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../state/contacts_state.dart';
import '../../state/groups_state.dart';
import '../../widgets/contact_tile.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/group_tile.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ContactsState>().refreshContacts();
      context.read<GroupsState>().refresh();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() {
    return Future.wait([
      context.read<ContactsState>().refreshContacts(q: _search.text.trim()),
      context.read<GroupsState>().refresh(),
    ]);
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
                  title: const Text('Add someone'),
                  subtitle: const Text('Type a name and a few notes'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/contacts/new');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.import_contacts_outlined),
                  title: const Text('From your phone'),
                  subtitle: const Text('Choose people from your phone book'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/contacts/import');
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
    final groupsState = context.watch<GroupsState>();
    final contacts = state.active;
    final groups = groupsState.groups;
    final searching = _search.text.trim().isNotEmpty;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('People'),
        actions: [
          IconButton(
            tooltip: 'From your phone',
            onPressed: () => context.push('/contacts/import'),
            icon: const Icon(Icons.import_contacts_outlined),
          ),
          TextButton(
            onPressed: () => context.push('/archive'),
            child: const Text('Archive'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddSheet,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: 'Search by name',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          _reload();
                          setState(() {});
                        },
                      ),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _reload(),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _reload,
              child: contacts.isEmpty && groups.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 64),
                        if (state.loadingContacts || groupsState.loading)
                          const Center(
                            child: EmberLoader(
                              size: 56,
                              label: 'Gathering people…',
                            ),
                          )
                        else ...[
                          Center(
                            child: Text(
                              'No one here yet',
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: FilledButton(
                              onPressed: () => context.push('/contacts/new'),
                              child: const Text('Add someone'),
                            ),
                          ),
                          Center(
                            child: TextButton(
                              onPressed: () => context.push('/contacts/import'),
                              child: const Text('From your phone'),
                            ),
                          ),
                          Center(
                            child: TextButton(
                              onPressed: () => context.push('/groups/new'),
                              child: const Text('New group'),
                            ),
                          ),
                        ],
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 88),
                      children: [
                        if (!searching && groups.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
                            child: Text(
                              'Groups',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          ...groups.map(
                            (g) => GroupTile(
                              group: g,
                              onTap: () => context.push('/groups/${g.id}'),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 16, 4),
                            child: Text(
                              'People',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        if (contacts.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                            child: Text(
                              searching
                                  ? 'No matching people'
                                  : 'No people yet — add someone or create a group.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          ...contacts.map(
                            (c) => ContactTile(
                              contact: c,
                              pulse: state.recentlyLogged(c.id),
                              onTap: () => context.push('/contacts/${c.id}'),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
