import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../state/contacts_state.dart';
import '../../widgets/contact_tile.dart';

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
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() {
    return context.read<ContactsState>().refreshContacts(q: _search.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ContactsState>();
    final contacts = state.active;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          TextButton(
            onPressed: () => context.push('/archive'),
            child: const Text('Archive'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/contacts/new'),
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
                border: const OutlineInputBorder(),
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
              child: contacts.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 64),
                        Center(
                          child: Text(
                            state.loadingContacts
                                ? 'Loading…'
                                : 'No active contacts yet',
                          ),
                        ),
                        if (!state.loadingContacts)
                          Center(
                            child: TextButton(
                              onPressed: () => context.push('/contacts/new'),
                              child: const Text('Add a contact'),
                            ),
                          ),
                      ],
                    )
                  : ListView.builder(
                      itemCount: contacts.length,
                      itemBuilder: (context, i) {
                        final c = contacts[i];
                        return ContactTile(
                          contact: c,
                          onTap: () => context.push('/contacts/${c.id}'),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ContactsState>().refreshContacts(status: 'archived');
    });
  }

  @override
  Widget build(BuildContext context) {
    final archived = context.watch<ContactsState>().archived;
    return Scaffold(
      appBar: AppBar(title: const Text('Archive')),
      body: RefreshIndicator(
        onRefresh: () =>
            context.read<ContactsState>().refreshContacts(status: 'archived'),
        child: archived.isEmpty
            ? ListView(
                children: const [
                  SizedBox(height: 80),
                  Center(child: Text('No archived contacts')),
                ],
              )
            : ListView.builder(
                itemCount: archived.length,
                itemBuilder: (context, i) {
                  final c = archived[i];
                  return ContactTile(
                    contact: c,
                    trailingLabel: 'Archived',
                    onTap: () => context.push('/contacts/${c.id}'),
                  );
                },
              ),
      ),
    );
  }
}
