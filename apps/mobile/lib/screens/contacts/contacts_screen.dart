import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../state/contacts_state.dart';
import '../../widgets/contact_tile.dart';
import '../../widgets/ember_loader.dart';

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
        title: const Text('People'),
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
                        if (state.loadingContacts)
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
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                          Center(
                            child: TextButton(
                              onPressed: () => context.push('/contacts/new'),
                              child: const Text('Add someone'),
                            ),
                          ),
                        ],
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: contacts.length,
                      itemBuilder: (context, i) {
                        final c = contacts[i];
                        return ContactTile(
                          contact: c,
                          pulse: state.recentlyLogged(c.id),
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
