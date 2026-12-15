import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../state/contacts_state.dart';
import '../../widgets/contact_tile.dart';

/// Archived contacts list (PRD H2). Restore lives on contact detail.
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
                children: [
                  const SizedBox(height: 80),
                  Center(
                    child: Text(
                      'Nobody is resting here',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                ],
              )
            : ListView.builder(
                itemCount: archived.length,
                itemBuilder: (context, i) {
                  final c = archived[i];
                  return ContactTile(
                    contact: c,
                    trailingLabel: 'Resting in the archive',
                    onTap: () => context.push('/contacts/${c.id}'),
                  );
                },
              ),
      ),
    );
  }
}
