import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/contact.dart';
import '../../state/contacts_state.dart';
import '../../theme/ember_theme.dart';
import '../../theme/warm_copy.dart';
import '../../widgets/contact_tile.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/ember_mark.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ContactsState>().refreshHome();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ContactsState>();
    final home = state.home;
    final bucketsEmpty = home.bucketsEmpty;
    final noContactsYet = bucketsEmpty && !home.hasAnyContacts;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;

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
        onPressed: () => context.push('/contacts/new'),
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
                              onPressed: () => context.push('/contacts/new'),
                              child: const Text('Add someone'),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: () => context.push('/contacts/import'),
                              child: const Text('From your phone'),
                            ),
                          ],
                        )
                      : bucketsEmpty
                          ? ListView(
                              padding: const EdgeInsets.all(24),
                              children: [
                                const SizedBox(height: 48),
                                Text(
                                  'Everyone feels close for now',
                                  style: Theme.of(context).textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'You have ${home.activeCount} ${home.activeCount == 1 ? 'person' : 'people'} here. '
                                  'Nobody is waiting on a hello today'
                                  '${home.okCount > 0 ? ', and ${home.okCount} ${home.okCount == 1 ? 'is' : 'are'} still glowing' : ''}'
                                  '${home.activeCount > home.okCount ? '. Some may like a reminder rhythm' : ''}'
                                  '.',
                                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 20),
                                OutlinedButton(
                                  onPressed: () => context.go('/contacts'),
                                  child: const Text('See people'),
                                ),
                              ],
                            )
                          : ListView(
                              children: [
                                if (home.overdue.isNotEmpty)
                                  _Section(
                                    title: homeSectionTitle('overdue'),
                                    contacts: home.overdue,
                                    pulseId: state,
                                  ),
                                if (home.due.isNotEmpty)
                                  _Section(
                                    title: homeSectionTitle('due'),
                                    contacts: home.due,
                                    pulseId: state,
                                  ),
                                if (home.upcoming.isNotEmpty)
                                  _Section(
                                    title: homeSectionTitle('upcoming'),
                                    contacts: home.upcoming,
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
  });

  final String title;
  final List<Contact> contacts;
  final ContactsState pulseId;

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
            onTap: () => context.push('/contacts/${c.id}'),
          ),
        ),
      ],
    );
  }
}
