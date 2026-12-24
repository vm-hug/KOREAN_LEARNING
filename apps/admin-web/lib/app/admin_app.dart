import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../features/admin/admin_pages.dart';

final platformClientProvider = Provider<PlatformClient>(
  (ref) => throw StateError('Khởi tạo PlatformClient trước khi chạy app.'),
);

final _sessionProvider = Provider<SessionController>((ref) {
  final session = SessionController(
    ref.watch(platformClientProvider),
    staffPortal: true,
  );
  ref.onDispose(session.dispose);
  return session;
});

const _authRoutes = {
  AuthMode.signIn: '/login',
  AuthMode.reset: '/forgot-password',
};

String? adminRedirect(
  SessionPhase phase,
  String path, {
  required bool isAdmin,
}) {
  if (phase == SessionPhase.checking || phase == SessionPhase.failed) {
    return path == '/session' ? null : '/session';
  }
  final authRoute = _authRoutes.containsValue(path);
  if (phase == SessionPhase.signedOut) return authRoute ? null : '/login';
  if (!isAdmin && (path == '/users' || path == '/audit')) return '/dashboard';
  return authRoute || path == '/' || path == '/session' ? '/dashboard' : null;
}

final _routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(_sessionProvider);
  final router = GoRouter(
    initialLocation: '/session',
    refreshListenable: session,
    redirect: (context, state) => adminRedirect(
      session.phase,
      state.matchedLocation,
      isAdmin: session.profile?['role'] == 'ADMIN',
    ),
    routes: [
      GoRoute(path: '/', redirect: (context, state) => '/dashboard'),
      GoRoute(
        path: '/session',
        builder: (context, state) => SessionGate(session: session),
      ),
      for (final entry in _authRoutes.entries)
        GoRoute(
          path: entry.value,
          builder: (context, state) => AuthPage(
            key: ValueKey(entry.key),
            session: session,
            staffPortal: true,
            mode: entry.key,
            navigate: (mode) => context.go(_authRoutes[mode]!),
          ),
        ),
      ShellRoute(
        builder: (context, state, child) =>
            _Shell(session: session, path: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => Dashboard(session: session),
          ),
          GoRoute(
            path: '/words',
            builder: (context, state) => VocabularyPage(
              api: session.api,
              staffRole: session.profile!['role'] as String,
            ),
          ),
          GoRoute(
            path: '/decks',
            builder: (context, state) => DeckLibraryPage(
              api: session.api,
              staffRole: session.profile!['role'] as String,
              openDeck: (id) => context.push('/decks/$id'),
            ),
          ),
          GoRoute(
            path: '/decks/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return DeckDetailPage(
                key: ValueKey(id),
                api: session.api,
                id: id,
                staffRole: session.profile!['role'] as String,
                goBack: () =>
                    context.canPop() ? context.pop() : context.go('/decks'),
              );
            },
          ),
          GoRoute(
            path: '/users',
            builder: (context, state) => UserDirectory(session: session),
          ),
          GoRoute(
            path: '/audit',
            builder: (context, state) => AuditDirectory(session: session),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class AdminApp extends ConsumerWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Quản trị Học Hàn',
    debugShowCheckedModeBanner: false,
    theme: learningTheme(),
    routerConfig: ref.watch(_routerProvider),
  );
}

class _Shell extends StatelessWidget {
  const _Shell({
    required this.session,
    required this.path,
    required this.child,
  });

  final SessionController session;
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final links = [
      ('/dashboard', 'Tổng quan', Icons.dashboard_outlined),
      ('/words', 'Từ vựng', Icons.translate),
      ('/decks', 'Bộ thẻ', Icons.style_outlined),
      if (session.profile?['role'] == 'ADMIN') ...[
        ('/users', 'Tài khoản', Icons.people_outline),
        ('/audit', 'Nhật ký', Icons.history),
      ],
    ];
    final selected = links.indexWhere(
      (link) => path == link.$1 || path.startsWith('${link.$1}/'),
    );
    final wide = MediaQuery.sizeOf(context).width >= 800;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản trị Học Hàn'),
        actions: [
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: session.signOut,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: Row(
        children: [
          if (wide && links.length > 1)
            NavigationRail(
              extended: true,
              selectedIndex: selected < 0 ? null : selected,
              leading: const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: BrandMark(),
              ),
              onDestinationSelected: (index) => context.go(links[index].$1),
              destinations: [
                for (final link in links)
                  NavigationRailDestination(
                    icon: Icon(link.$3),
                    label: Text(link.$2),
                  ),
              ],
            ),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: wide || links.length == 1
          ? null
          : NavigationBar(
              selectedIndex: selected < 0 ? 0 : selected,
              onDestinationSelected: (index) => context.go(links[index].$1),
              destinations: [
                for (final link in links)
                  NavigationDestination(icon: Icon(link.$3), label: link.$2),
              ],
            ),
    );
  }
}
