import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../features/admin/admin_pages.dart';
import '../features/admin/commerce_page.dart';
import '../features/admin/dashboard_page.dart';
import '../features/admin/skill_content_page.dart';
import '../features/admin/practice_content_page.dart';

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
  if (!isAdmin &&
      (path == '/users' || path == '/audit' || path == '/commerce')) {
    return '/dashboard';
  }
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
        builder: (context, state, child) => AdminShell(
          session: session,
          path: state.matchedLocation,
          child: child,
        ),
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
            path: '/skills',
            redirect: (context, state) => SkillSection.grammar.path,
          ),
          for (final section in SkillSection.values)
            GoRoute(
              path: section.path,
              builder: (context, state) => SkillContentPage(
                key: ValueKey(section),
                api: session.api,
                isAdmin: session.profile?['role'] == 'ADMIN',
                section: section,
              ),
            ),
          GoRoute(
            path: '/practice-content',
            builder: (context, state) => PracticeContentPage(
              api: session.api,
              isAdmin: session.profile?['role'] == 'ADMIN',
            ),
          ),
          GoRoute(
            path: '/commerce',
            builder: (context, state) => CommercePage(api: session.api),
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
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(_routerProvider);
    return LearningThemeSettings(
      builder: (mode) => MaterialApp.router(
        title: 'Quản trị Học Hàn',
        debugShowCheckedModeBanner: false,
        theme: learningTheme(),
        darkTheme: learningTheme(brightness: Brightness.dark),
        themeMode: mode,
        themeAnimationDuration: const Duration(milliseconds: 250),
        themeAnimationCurve: Curves.easeInOut,
        routerConfig: router,
      ),
    );
  }
}

class AdminShell extends StatelessWidget {
  const AdminShell({
    super.key,
    required this.session,
    required this.path,
    required this.child,
  });

  final SessionController session;
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final navigation = _AdminNavigation(
      path: path,
      isAdmin: session.profile?['role'] == 'ADMIN',
    );
    return Scaffold(
      drawer: wide
          ? null
          : Drawer(
              width: 256,
              backgroundColor: ink,
              child: SafeArea(child: navigation),
            ),
      appBar: AppBar(
        leading: wide
            ? null
            : Builder(
                builder: (context) => IconButton(
                  tooltip: 'Mở menu quản trị',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                ),
              ),
        title: const Text(
          'Quản trị Học Hàn',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          const ThemeToggleButton(),
          _AccountActions(session: session),
        ],
      ),
      body: Row(
        children: [
          if (wide) SizedBox(width: 228, child: navigation),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _AdminNavigation extends StatelessWidget {
  const _AdminNavigation({required this.path, required this.isAdmin});

  final String path;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final links = [
      ('/dashboard', 'Tổng quan', Icons.dashboard_outlined),
      ('/words', 'Từ vựng', Icons.translate),
      ('/decks', 'Bộ thẻ', Icons.style_outlined),
      ('/skills', 'Kỹ năng', Icons.school_outlined),
      ('/practice-content', 'Truyện và TOPIK', Icons.auto_stories_outlined),
      if (isAdmin) ...[
        ('/commerce', 'Thương mại', Icons.storefront_outlined),
        ('/users', 'Tài khoản', Icons.people_outline),
      ],
    ];
    return Material(
      color: ink,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 24, 14, 12),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 24),
                  child: Row(
                    children: [
                      BrandMark(),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Học Hàn',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final (location, label, icon) in links)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: location == '/skills'
                        ? _SkillsSidebarMenu(
                            path: path,
                            active: path.startsWith('/skills'),
                          )
                        : _SidebarLink(
                            path: location,
                            label: label,
                            icon: icon,
                            selected:
                                path == location ||
                                path.startsWith('$location/'),
                          ),
                  ),
              ],
            ),
          ),
          if (isAdmin)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(color: Colors.white24),
                  _SidebarLink(
                    path: '/audit',
                    label: 'Nhật ký quản trị',
                    icon: Icons.history,
                    selected: path == '/audit',
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

const _sidebarForeground = Color(0xFFCBD5E1);
final _sidebarShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(12),
);

class _SidebarLink extends StatelessWidget {
  const _SidebarLink({
    required this.path,
    required this.label,
    required this.icon,
    required this.selected,
    this.indented = false,
  });

  final String path, label;
  final IconData icon;
  final bool selected, indented;

  @override
  Widget build(BuildContext context) => ListTile(
    selected: selected,
    dense: indented,
    contentPadding: indented
        ? const EdgeInsets.symmetric(horizontal: 12)
        : null,
    iconColor: _sidebarForeground,
    textColor: _sidebarForeground,
    selectedTileColor: const Color(0xFF26385E),
    selectedColor: Colors.white,
    shape: _sidebarShape,
    leading: Icon(icon, size: indented ? 18 : 21),
    title: Text(label),
    onTap: () {
      final scaffold = Scaffold.maybeOf(context);
      if (scaffold?.isDrawerOpen == true) scaffold!.closeDrawer();
      context.go(path);
    },
  );
}

class _SkillsSidebarMenu extends StatelessWidget {
  const _SkillsSidebarMenu({required this.path, required this.active});

  final String path;
  final bool active;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: ValueKey(active),
    initiallyExpanded: active,
    shape: _sidebarShape,
    collapsedShape: _sidebarShape,
    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 0, 6),
    iconColor: Colors.white,
    collapsedIconColor: _sidebarForeground,
    textColor: Colors.white,
    collapsedTextColor: active ? Colors.white : _sidebarForeground,
    leading: const Icon(Icons.school_outlined, size: 21),
    title: const Text('Kỹ năng'),
    children: [
      for (final section in SkillSection.values)
        _SidebarLink(
          path: section.path,
          label: section.label,
          icon: section.icon,
          selected: path == section.path,
          indented: true,
        ),
    ],
  );
}

class _AccountActions extends StatelessWidget {
  const _AccountActions({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final profile = session.profile;
    if (profile == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final email = profile['email'] as String? ?? '';
    final role = switch (profile['role']) {
      'ADMIN' => 'Quản trị viên',
      'CONTENT_MANAGER' => 'Quản lý nội dung',
      _ => 'Học viên',
    };
    final imageId = profile['avatarMediaId'] as String?;
    final width = MediaQuery.sizeOf(context).width;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6, end: 12),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: (width * .31).clamp(88.0, 240.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (email.isNotEmpty)
                  Tooltip(
                    message: email,
                    excludeFromSemantics: true,
                    child: Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                Text(
                  role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<void>(
            tooltip: 'Tài khoản',
            position: PopupMenuPosition.under,
            itemBuilder: (menuContext) => [
              PopupMenuItem<void>(
                onTap: () => learningAction(context, session.signOut),
                child: const ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(Icons.logout),
                  title: Text('Đăng xuất'),
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: _AccountAvatar(
                key: ValueKey((profile['id'], imageId)),
                api: session.api,
                imageId: imageId,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountAvatar extends StatefulWidget {
  const _AccountAvatar({super.key, required this.api, required this.imageId});

  final PlatformClient api;
  final String? imageId;

  @override
  State<_AccountAvatar> createState() => _AccountAvatarState();
}

class _AccountAvatarState extends State<_AccountAvatar> {
  late final Future<Uint8List>? _image = switch (widget.imageId) {
    final String id => widget.api.image(id),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const person = Center(child: Icon(Icons.person_outline_rounded, size: 20));
    return FutureBuilder<Uint8List>(
      future: _image,
      builder: (context, snapshot) {
        final image = snapshot.data;
        return CircleAvatar(
          radius: 19,
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.primary,
          child: image == null
              ? person
              : ClipOval(
                  child: Image.memory(
                    image,
                    width: 38,
                    height: 38,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (context, error, stackTrace) => person,
                  ),
                ),
        );
      },
    );
  }
}
