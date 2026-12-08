import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../state/contacts_state.dart';
import '../../widgets/contact_tile.dart';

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

    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/contacts/new'),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add contact'),
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<ContactsState>().refreshHome(),
        child: state.loadingHome && bucketsEmpty && state.error == null
            ? ListView(
                children: const [
                  SizedBox(height: 120),
                  Center(child: CircularProgressIndicator()),
                ],
              )
            : state.error != null && bucketsEmpty
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 48),
                      Text(
                        'Couldn’t load Home',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        state.error!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.error,
                            ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () =>
                            context.read<ContactsState>().refreshHome(),
                        child: const Text('Try again'),
                      ),
                    ],
                  )
                : noContactsYet
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          const SizedBox(height: 48),
                          Text(
                            'Add your first contact',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Add people you want to stay in touch with and set a cadence. Due and overdue contacts will show up here.',
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: () => context.push('/contacts/new'),
                            child: const Text('Add contact'),
                          ),
                        ],
                      )
                    : bucketsEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(24),
                            children: [
                              const SizedBox(height: 48),
                              Text(
                                'Nobody needs a nudge yet',
                                style: Theme.of(context).textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'You have ${home.activeCount} active contact${home.activeCount == 1 ? '' : 's'}. '
                                'None are overdue, due, or coming up in the next 7 days'
                                '${home.okCount > 0 ? ' (${home.okCount} on cadence and all clear)' : ''}'
                                '${home.activeCount > home.okCount ? ' — some may need a cadence set' : ''}'
                                '.',
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: 20),
                              OutlinedButton(
                                onPressed: () => context.go('/contacts'),
                                child: const Text('View contacts'),
                              ),
                            ],
                          )
                        : ListView(
                            children: [
                              if (home.overdue.isNotEmpty)
                                _Section(
                                  title: 'Overdue',
                                  color: const Color(0xFFB42318),
                                  children: home.overdue
                                      .map(
                                        (c) => ContactTile(
                                          contact: c,
                                          onTap: () =>
                                              context.push('/contacts/${c.id}'),
                                        ),
                                      )
                                      .toList(),
                                ),
                              if (home.due.isNotEmpty)
                                _Section(
                                  title: 'Due now',
                                  color: const Color(0xFFB54708),
                                  children: home.due
                                      .map(
                                        (c) => ContactTile(
                                          contact: c,
                                          onTap: () =>
                                              context.push('/contacts/${c.id}'),
                                        ),
                                      )
                                      .toList(),
                                ),
                              if (home.upcoming.isNotEmpty)
                                _Section(
                                  title: 'Coming up',
                                  color: const Color(0xFF027A48),
                                  children: home.upcoming
                                      .map(
                                        (c) => ContactTile(
                                          contact: c,
                                          onTap: () =>
                                              context.push('/contacts/${c.id}'),
                                        ),
                                      )
                                      .toList(),
                                ),
                              const SizedBox(height: 88),
                            ],
                          ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.color,
    required this.children,
  });

  final String title;
  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        ...children,
      ],
    );
  }
}
