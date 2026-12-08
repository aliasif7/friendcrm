import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/contacts/archive_screen.dart';
import 'screens/contacts/contact_detail_screen.dart';
import 'screens/contacts/contact_form_screen.dart';
import 'screens/contacts/contacts_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/shell.dart';
import 'services/push_service.dart';
import 'services/token_store.dart';
import 'state/auth_state.dart';
import 'state/contacts_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final tokens = TokenStore();
  final auth = AuthState(tokens);
  final push = PushService(
    registerDevice: auth.registerDevice,
  );
  await push.init();
  await auth.bootstrap();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => ContactsState(auth.client)),
        ChangeNotifierProvider.value(value: push),
      ],
      child: FriendCrmApp(auth: auth, push: push),
    ),
  );
}

class FriendCrmApp extends StatefulWidget {
  const FriendCrmApp({super.key, required this.auth, required this.push});

  final AuthState auth;
  final PushService push;

  @override
  State<FriendCrmApp> createState() => _FriendCrmAppState();
}

class _FriendCrmAppState extends State<FriendCrmApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    widget.push.onOpenContact = (contactId) {
      _router.go('/contacts/$contactId');
    };

    _router = GoRouter(
      initialLocation: widget.auth.isAuthenticated ? '/home' : '/',
      refreshListenable: widget.auth,
      redirect: (context, state) {
        final loggedIn = widget.auth.isAuthenticated;
        final loc = state.matchedLocation;
        final authRoute = loc == '/' ||
            loc == '/signup' ||
            loc == '/forgot-password' ||
            loc.startsWith('/reset-password');
        if (!loggedIn && !authRoute) return '/';
        if (loggedIn && (loc == '/' || loc == '/signup')) return '/home';
        return null;
      },
      routes: [
        GoRoute(path: '/', builder: (_, _) => const WelcomeScreen()),
        GoRoute(path: '/signup', builder: (_, _) => const SignupScreen()),
        GoRoute(
          path: '/forgot-password',
          builder: (_, _) => const ForgotPasswordScreen(),
        ),
        GoRoute(
          path: '/reset-password',
          builder: (context, state) => ResetPasswordScreen(
            token: state.uri.queryParameters['token'],
          ),
        ),
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) =>
              AppShell(navigationShell: navigationShell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/contacts',
                  builder: (_, _) => const ContactsScreen(),
                  routes: [
                    GoRoute(
                      path: 'new',
                      builder: (_, _) => const ContactFormScreen(),
                    ),
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => ContactDetailScreen(
                        contactId: state.pathParameters['id']!,
                      ),
                      routes: [
                        GoRoute(
                          path: 'edit',
                          builder: (context, state) => ContactFormScreen(
                            contactId: state.pathParameters['id'],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/settings',
                  builder: (_, _) => const SettingsScreen(),
                ),
              ],
            ),
          ],
        ),
        GoRoute(path: '/archive', builder: (_, _) => const ArchiveScreen()),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1F6B4F),
      brightness: Brightness.light,
    );

    return MaterialApp.router(
      title: 'Friend CRM',
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        appBarTheme: AppBarTheme(
          backgroundColor: scheme.surface,
          foregroundColor: scheme.onSurface,
          elevation: 0,
          centerTitle: false,
        ),
      ),
      routerConfig: _router,
    );
  }
}
