import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../features/assistant/assistant_ui.dart';
import '../features/assistant/quiz_draft_page.dart';
import '../features/assistant/scan_page.dart';
import '../features/assistant/tutor_page.dart';
import '../features/auth/ios_google_sign_in.dart';
import '../features/commerce/purchase_pages.dart';
import '../features/profile/profile_page.dart';
import '../features/offline/offline_pages.dart';
import '../features/offline/offline_store.dart';
import '../features/vocabulary/vocabulary_files_page.dart';
import '../features/practice/practice_pages.dart';
import '../features/skills/skills_pages.dart';
import '../features/skills/writing_page.dart';
import '../features/skills/weekly_pages.dart';
import '../features/learning/push_device.dart';
import '../features/learning/reminders_page.dart';
import '../features/learning/statistics_page.dart';
import '../features/learning/study_home.dart';
import '../features/learning/study_pages.dart';
import 'launch_transition.dart';
import 'learning_navigation.dart';

final platformClientProvider = Provider<PlatformClient>(
  (ref) => throw StateError('Khởi tạo PlatformClient trước khi chạy app.'),
);

final _offlineProvider = Provider<OfflineStore>((ref) {
  final store = OfflineStore();
  ref.onDispose(() => unawaited(store.close()));
  return store;
});

final _sessionProvider = Provider<SessionController>((ref) {
  final api = ref.watch(platformClientProvider);
  final store = ref.watch(_offlineProvider);
  final session = SessionController(
    api,
    hasOfflineData: (uid) => store.hasLocalData(offlineOwner(api, uid)),
    clearOfflineData: store.clear,
    nativeGoogleSignIn:
        !kIsWeb &&
            defaultTargetPlatform == TargetPlatform.iOS &&
            !AppConfig.usesEmulator
        ? signInToGoogleOnIos
        : null,
  );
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
  String? returnTo,
}) {
  if (phase == SessionPhase.checking || phase == SessionPhase.failed) {
    return path == '/session' ? null : '/session';
  }
  if (phase == SessionPhase.offline) {
    return path == '/offline' || path.startsWith('/offline/study/')
        ? null
        : '/offline';
  }
  final authRoute = _authRoutes.containsValue(path);
  if (phase == SessionPhase.signedOut) return authRoute ? null : '/login';
  if (!onboarded) return path == '/onboarding' ? null : '/onboarding';
  return authRoute || path == '/session' || path == '/' || path == '/onboarding'
      ? (returnTo ?? '/home')
      : null;
}

final _routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(_sessionProvider);
  final push = PushDevice(session.api);
  final offline = ref.watch(_offlineProvider);
  String? pendingReturn;
  final router = GoRouter(
    initialLocation: '/session',
    refreshListenable: session,
    redirect: (context, state) {
      final path = state.matchedLocation;
      if (session.phase == SessionPhase.checking &&
          path != '/session' &&
          path != '/' &&
          path != '/onboarding' &&
          !_authRoutes.containsValue(path)) {
        pendingReturn ??= Uri(
          path: state.uri.path,
          queryParameters: state.uri.queryParameters.isEmpty
              ? null
              : state.uri.queryParameters,
        ).toString();
      }
      final onboarded = session.profile?['onboardingComplete'] == true;
      final target = learnerRedirect(
        session.phase,
        path,
        onboarded: onboarded,
        returnTo: pendingReturn,
      );
      if (session.phase == SessionPhase.ready &&
          onboarded &&
          target != null &&
          target == pendingReturn) {
        pendingReturn = null;
      }
      return target;
    },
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
      GoRoute(
        path: '/offline',
        builder: (context, state) => OfflineLibraryPage(
          key: ValueKey(state.uri.toString()),
          session: session,
          store: offline,
          deck: state.uri.queryParameters['deck'],
          title: state.uri.queryParameters['title'],
        ),
        routes: [
          GoRoute(
            path: 'study/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return OfflineStudyPage(
                key: ValueKey(id),
                session: session,
                store: offline,
                id: id,
              );
            },
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) => _LearningShell(
          path: state.uri.path,
          backPath: learningToolBackPath(state.uri),
          push: push,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => StudyHome(api: session.api),
          ),
          GoRoute(
            path: '/dictionary',
            builder: (context, state) => VocabularyPage(
              key: ValueKey(state.uri.toString()),
              api: session.api,
              initialQuery: state.uri.queryParameters['q'] ?? '',
              initialCategory: state.uri.queryParameters['category'],
              initialSaved: state.uri.queryParameters['saved'] == 'true',
            ),
          ),
          GoRoute(
            path: '/vocabulary-import',
            builder: (context, state) => VocabularyFilesPage(api: session.api),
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
                openOffline: (title) => context.push(
                  Uri(
                    path: '/offline',
                    queryParameters: {'deck': id, 'title': title},
                  ).toString(),
                ),
                exportPdf: (button) =>
                    exportVocabulary(button, session.api, id),
                openPurchase: (deckId) async {
                  await context.push('/purchase/$deckId');
                },

                goBack: () =>
                    context.canPop() ? context.pop() : context.go('/decks'),
                showBackAction: showDetailBackAction(context),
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
            path: '/purchase/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return PurchaseDeckPage(
                key: ValueKey(id),
                api: session.api,
                deckId: id,
              );
            },
          ),
          for (final story in [true, false])
            GoRoute(
              path: story ? '/skills/stories' : '/skills/topik',
              builder: (context, state) => PracticeCatalogPage(
                key: ValueKey(story),
                api: session.api,
                story: story,
              ),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (context, state) {
                    final id = state.pathParameters['id']!;
                    return story
                        ? StoryPage(key: ValueKey(id), api: session.api, id: id)
                        : TopikExamPage(
                            key: ValueKey(id),
                            api: session.api,
                            id: id,
                          );
                  },
                ),
              ],
            ),
          GoRoute(
            path: '/skills/practice/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return PracticeAttemptPage(
                key: ValueKey(id),
                api: session.api,
                id: id,
              );
            },
          ),
          GoRoute(
            path: '/purchases',
            builder: (context, state) => PurchaseHistoryPage(api: session.api),
          ),
          GoRoute(
            path: '/purchases/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return PurchaseOrderPage(
                key: ValueKey(id),
                api: session.api,
                id: id,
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
            path: '/skills',
            builder: (context, state) => const SkillsPage(),
          ),
          GoRoute(
            path: '/skills/writing',
            builder: (context, state) => WritingPage(api: session.api),
          ),
          for (final kind in ['listening', 'sentence', 'grammar'])
            GoRoute(
              path: '/skills/$kind',
              builder: (context, state) => SkillCatalogPage(
                key: ValueKey(kind),
                api: session.api,
                kind: kind,
              ),
            ),
          GoRoute(
            path: '/skills/grammar/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return GrammarLessonPage(
                key: ValueKey(id),
                api: session.api,
                id: id,
              );
            },
          ),
          GoRoute(
            path: '/skills/exercises/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return SkillExercisePage(
                key: ValueKey(id),
                api: session.api,
                id: id,
              );
            },
          ),
          GoRoute(
            path: '/skills/weekly',
            builder: (context, state) => WeeklyQuizPage(api: session.api),
          ),
          GoRoute(
            path: '/skills/weekly/:id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return WeeklyAttemptPage(
                key: ValueKey(id),
                api: session.api,
                id: id,
              );
            },
          ),
          GoRoute(
            path: '/mistakes/quiz',
            builder: (context, state) => QuizMistakesPage(api: session.api),
          ),
          GoRoute(
            path: '/quiz-drafts',
            builder: (context, state) => QuizDraftPage(api: session.api),
          ),
          GoRoute(
            path: '/quiz-drafts/:id',
            builder: (context, state) => QuizDraftPracticePage(
              key: ValueKey(state.pathParameters['id']),
              id: state.pathParameters['id']!,
              api: session.api,
            ),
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
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(_routerProvider);
    return LearningThemeSettings(
      builder: (mode) => MaterialApp.router(
        title: 'Học Hàn',
        debugShowCheckedModeBanner: false,
        theme: learningTheme(),
        darkTheme: learningTheme(brightness: Brightness.dark),
        themeMode: mode,
        themeAnimationDuration: const Duration(milliseconds: 250),
        themeAnimationCurve: Curves.easeInOut,
        builder: (context, child) =>
            LaunchTransition(child: child ?? const SizedBox.shrink()),
        routerConfig: router,
      ),
    );
  }
}

class _LearningShell extends StatefulWidget {
  const _LearningShell({
    required this.path,
    required this.backPath,
    required this.push,
    required this.child,
  });
  final String path;
  final String? backPath;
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
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final backPath = widget.backPath;
    final focused =
        widget.path == '/study' ||
        [
          '/skills/writing',
          '/skills/exercises/',
          '/skills/weekly/',
          '/skills/practice/',
        ].any(widget.path.startsWith);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: backPath == null
            ? null
            : LearningToolBackButton(fallback: backPath),
        title: const Text(
          'Học Hàn',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          const ThemeToggleButton(),
          IconButton(
            tooltip: 'Ôn offline',
            onPressed: () => context.push('/offline'),
            icon: const Icon(Icons.download_for_offline_outlined),
          ),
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
      body: SafeArea(
        child: Row(
          children: [
            if (wide && !focused) ...[
              NavigationRail(
                extended: true,
                leading: const Padding(
                  padding: EdgeInsets.only(bottom: 18),
                  child: BrandMark(),
                ),
                selectedIndex: selected,
                onDestinationSelected: (i) => context.go(links[i].$1),
                destinations: [
                  for (final link in links)
                    NavigationRailDestination(
                      icon: Icon(link.$3),
                      label: Text(link.$2),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
            ],
            Expanded(child: widget.child),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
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
