import 'dart:async';

import 'package:flutter/foundation.dart';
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
import 'screens/contacts/import_contacts_screen.dart';
import 'screens/groups/group_detail_screen.dart';
import 'screens/groups/group_form_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/share/share_ingest_screen.dart';
import 'screens/shell.dart';
import 'services/force_update.dart';
import 'services/push_service.dart';
import 'services/share_ingest.dart';
import 'services/share_intent_listener.dart';
import 'services/token_store.dart';
import 'state/auth_state.dart';
import 'state/contacts_state.dart';
import 'state/groups_state.dart';
import 'theme/ember_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/ember_loader.dart';
import 'widgets/force_update_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const EmberBootstrap());
}

/// Shows the branded splash while theme, push, and auth finish starting.
///
/// Network / Firebase stalls cannot pin the splash forever: push and auth each
/// have timeouts, and any failure falls through to the welcome / login route.
class EmberBootstrap extends StatefulWidget {
  const EmberBootstrap({super.key});

  @override
  State<EmberBootstrap> createState() => _EmberBootstrapState();
}

class _EmberBootstrapState extends State<EmberBootstrap> {
  static const _minSplash = Duration(milliseconds: 400);
  static const _themeTimeout = Duration(seconds: 3);
  static const _pushTimeout = Duration(seconds: 8);

  AuthState? _auth;
  ThemeController? _theme;
  PushService? _push;
  ForceUpdateRequirement? _forceUpdate;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final started = DateTime.now();
    final tokens = TokenStore();
    final auth = AuthState(tokens);
    final theme = ThemeController();
    final push = PushService(
      registerDevice: auth.registerDevice,
      unregisterDevice: auth.unregisterDevice,
    );

    // Block outdated TestFlight / Play installs before auth or push work.
    final forceUpdate = await ForceUpdateChecker().check();
    if (!mounted) return;
    if (forceUpdate.required) {
      setState(() => _forceUpdate = forceUpdate);
      return;
    }

    try {
      await theme.load().timeout(_themeTimeout);
    } on TimeoutException {
      debugPrint('Theme load timed out; continuing with default appearance');
    } catch (e) {
      debugPrint('Theme load failed: $e');
    }

    try {
      await push.init().timeout(_pushTimeout);
    } on TimeoutException {
      debugPrint('Push init timed out; continuing without FCM ready');
    } catch (e) {
      debugPrint('Push init failed: $e');
    }

    // AuthState.bootstrap has its own timeout and clears tokens on failure.
    await auth.bootstrap();

    final elapsed = DateTime.now().difference(started);
    if (elapsed < _minSplash) {
      await Future<void>.delayed(_minSplash - elapsed);
    }

    if (!mounted) return;
    setState(() {
      _auth = auth;
      _theme = theme;
      _push = push;
    });
  }

  @override
  Widget build(BuildContext context) {
    final forceUpdate = _forceUpdate;
    if (forceUpdate != null && forceUpdate.required) {
      return MaterialApp(
        title: 'Ember',
        debugShowCheckedModeBanner: false,
        theme: EmberTheme.light(),
        darkTheme: EmberTheme.dark(),
        themeMode: ThemeMode.dark,
        home: ForceUpdateScreen(requirement: forceUpdate),
      );
    }

    final auth = _auth;
    final theme = _theme;
    final push = _push;

    if (auth == null || theme == null || push == null) {
      return MaterialApp(
        title: 'Ember',
        debugShowCheckedModeBanner: false,
        theme: EmberTheme.light(),
        darkTheme: EmberTheme.dark(),
        themeMode: ThemeMode.dark,
        home: const EmberSplashScreen(),
      );
    }

    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => ContactsState(auth.client)),
        ChangeNotifierProvider(create: (_) => GroupsState(auth.client)),
        ChangeNotifierProvider.value(value: push),
        ChangeNotifierProvider.value(value: theme),
      ],
      child: EmberApp(auth: auth, push: push),
    );
  }
}

class EmberApp extends StatefulWidget {
  const EmberApp({super.key, required this.auth, required this.push});

  final AuthState auth;
  final PushService push;

  @override
  State<EmberApp> createState() => _EmberAppState();
}

class _EmberAppState extends State<EmberApp> {
  late final GoRouter _router;
  ShareIntentListener? _shareListener;
  SharePayload? _pendingShare;

  @override
  void initState() {
    super.initState();
    widget.push.onOpenContact = (contactId) {
      _router.go('/contacts/$contactId');
    };
    widget.push.onOpenGroup = (groupId) {
      _router.go('/groups/$groupId');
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
        GoRoute(
          path: '/share',
          builder: (context, state) {
            final extra = state.extra;
            return ShareIngestScreen(
              initial: extra is SharePayload ? extra : null,
            );
          },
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
                      path: 'import',
                      builder: (_, _) => const ImportContactsScreen(),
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
        GoRoute(
          path: '/groups/new',
          builder: (_, _) => const GroupFormScreen(),
        ),
        GoRoute(
          path: '/groups/:id',
          builder: (context, state) => GroupDetailScreen(
            groupId: state.pathParameters['id']!,
          ),
          routes: [
            GoRoute(
              path: 'edit',
              builder: (context, state) => GroupFormScreen(
                groupId: state.pathParameters['id'],
              ),
            ),
          ],
        ),
      ],
    );

    _shareListener = ShareIntentListener(onShare: _openShare);
    unawaited(_shareListener!.start());
    widget.auth.addListener(_flushPendingShare);
  }

  void _openShare(SharePayload payload) {
    if (!widget.auth.isAuthenticated) {
      _pendingShare = payload;
      return;
    }
    _router.go('/share', extra: payload);
  }

  void _flushPendingShare() {
    final pending = _pendingShare;
    if (!widget.auth.isAuthenticated || pending == null) return;
    _pendingShare = null;
    _router.go('/share', extra: pending);
  }

  @override
  void dispose() {
    widget.auth.removeListener(_flushPendingShare);
    _shareListener?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    return MaterialApp.router(
      title: 'Ember',
      theme: EmberTheme.light(),
      darkTheme: EmberTheme.dark(),
      themeMode: theme.mode,
      themeAnimationDuration: EmberTheme.motion,
      themeAnimationCurve: EmberTheme.motionCurve,
      routerConfig: _router,
    );
  }
}
