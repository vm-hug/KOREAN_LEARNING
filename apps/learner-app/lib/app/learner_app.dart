import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../features/assistant/assistant_ui.dart';
import '../features/assistant/scan_page.dart';
import '../features/assistant/tutor_page.dart';
import '../features/profile/profile_page.dart';
import '../features/learning/push_device.dart';
import '../features/learning/reminders_page.dart';
import '../features/learning/study_pages.dart';

final platformClientProvider = Provider<PlatformClient>(
  (ref) => throw StateError('Khởi tạo PlatformClient trước khi chạy app.'),
);

final _sessionProvider = Provider<SessionController>((ref) {
  final session = SessionController(ref.watch(platformClientProvider));
  ref.onDispose(session.dispose);
  return session;
});

const _authRoutes = {
  AuthMode.signIn: '/login',
  AuthMode.register: '/register',
  AuthMode.reset: '/forgot-password',
};

String? learnerRedirect(
  SessionPhase phase,
  String path, {
  bool onboarded = false,
}) {
  if (phase == SessionPhase.checking || phase == SessionPhase.failed) {
    return path == '/session' ? null : '/session';
  }
  final authRoute = _authRoutes.containsValue(path);
  if (phase == SessionPhase.signedOut) return authRoute ? null : '/login';
  if (!onboarded) return path == '/onboarding' ? null : '/onboarding';
  return authRoute || path == '/session' || path == '/' || path == '/onboarding'
      ? '/home'
      : null;
}

final _routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(_sessionProvider);
  final push = PushDevice(session.api);
  final router = GoRouter(
    initialLocation: '/session',
    refreshListenable: session,
    redirect: (context, state) => learnerRedirect(
      session.phase,
      state.matchedLocation,
      onboarded: session.profile?['onboardingComplete'] == true,
    ),
    routes: [
      GoRoute(path: '/', redirect: (context, state) => '/home'),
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
            mode: entry.key,
            navigate: (mode) => context.go(_authRoutes[mode]!),
          ),
        ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) =>
            ProfilePage(session: session, onboarding: true),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => ProfilePage(
          session: session,
          onSignOut: () => push.signOut(session),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            _LearningShell(path: state.uri.path, push: push, child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => StudyHome(session: session),
          ),
          GoRoute(
            path: '/dictionary',
            builder: (context, state) => VocabularyPage(api: session.api),
          ),
          GoRoute(
            path: '/decks',
            builder: (context, state) => DeckLibraryPage(
              api: session.api,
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
                openCopy: (copyId) => context.go('/decks/$copyId'),
                goBack: () =>
                    context.canPop() ? context.pop() : context.go('/decks'),
                startStudy: (order, direction) => context.go(
                  Uri(
                    path: '/study',
                    queryParameters: {
                      'deck': id,
                      'order': order,
                      'direction': ?direction,
                    },
                  ).toString(),
                ),
              );
            },
          ),
          GoRoute(
            path: '/study',
            builder: (context, state) => StudySessionPage(
              key: ValueKey(state.uri.toString()),
              api: session.api,
              params: state.uri.queryParameters,
            ),
          ),
          GoRoute(
            path: '/stats',
            builder: (context, state) => StatisticsPage(api: session.api),
          ),
          GoRoute(
            path: '/mistakes',
            builder: (context, state) => MistakesPage(api: session.api),
          ),
          GoRoute(
            path: '/reminders',
            builder: (context, state) =>
                RemindersPage(api: session.api, push: push),
          ),
          GoRoute(
            path: '/assistant',
            builder: (context, state) => const AssistantHub(),
          ),
          GoRoute(
            path: '/scan',
            builder: (context, state) => ScanPage(api: session.api),
          ),
          GoRoute(
            path: '/scan/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return ScanPage(key: ValueKey(id), api: session.api, id: id);
            },
          ),
          GoRoute(
            path: '/tutor',
            builder: (context, state) => TutorPage(api: session.api),
          ),
          GoRoute(
            path: '/tutor/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return TutorChatPage(key: ValueKey(id), api: session.api, id: id);
            },
          ),
          GoRoute(
            path: '/quiz-drafts',
            builder: (context, state) => QuizDraftPage(api: session.api),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class LearnerApp extends ConsumerWidget {
  const LearnerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Học Hàn',
    debugShowCheckedModeBanner: false,
    theme: learningTheme(),
    routerConfig: ref.watch(_routerProvider),
  );
}

class _LearningShell extends StatefulWidget {
  const _LearningShell({
    required this.path,
    required this.push,
    required this.child,
  });
  final String path;
  final PushDevice push;
  final Widget child;

  @override
  State<_LearningShell> createState() => _LearningShellState();
}

class _LearningShellState extends State<_LearningShell> {
  StreamSubscription<String>? reminders;

  @override
  void initState() {
    super.initState();
    reminders = widget.push.webReminders.listen((title) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(title),
          action: SnackBarAction(
            label: 'Xem lịch',
            onPressed: () => context.go('/reminders'),
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    unawaited(reminders?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const links = [
      ('/home', 'Trang học', Icons.home_outlined),
      ('/dictionary', 'Kho từ', Icons.translate),
      ('/decks', 'Bộ thẻ', Icons.style_outlined),
      ('/stats', 'Tiến độ', Icons.insights),
      ('/assistant', 'Trợ lý', Icons.auto_awesome_outlined),
    ];
    final matched = links.indexWhere(
      (item) => widget.path == item.$1 || widget.path.startsWith('${item.$1}/'),
    );
    final assistantPaths = ['/scan', '/tutor', '/quiz-drafts'];
    final isAssistantPath = assistantPaths.any(
      (path) => widget.path == path || widget.path.startsWith('$path/'),
    );
    final selected = isAssistantPath
        ? links.length - 1
        : matched.clamp(0, links.length - 1);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Học Hàn'),
        actions: [
          IconButton(
            tooltip: 'Nhắc học',
            onPressed: () => context.go('/reminders'),
            icon: const Icon(Icons.notifications_none),
          ),
          IconButton(
            tooltip: 'Hồ sơ và mục tiêu',
            onPressed: () => context.go('/profile'),
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
      body: SafeArea(child: widget.child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (i) => context.go(links[i].$1),
        destinations: [
          for (final link in links)
            NavigationDestination(icon: Icon(link.$3), label: link.$2),
        ],
      ),
    );
  }
}
