import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learner/app/launch_transition.dart';
import 'package:learner/app/learner_app.dart';
import 'package:learner/app/learning_navigation.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  test('Hồ sơ cần đăng nhập và hoàn tất thiết lập', () {
    expect(learnerRedirect(SessionPhase.checking, '/profile'), '/session');
    expect(learnerRedirect(SessionPhase.signedOut, '/profile'), '/login');
    expect(learnerRedirect(SessionPhase.ready, '/profile'), '/onboarding');
    expect(
      learnerRedirect(SessionPhase.ready, '/onboarding', onboarded: true),
      '/home',
    );
    expect(
      learnerRedirect(SessionPhase.ready, '/profile', onboarded: true),
      isNull,
    );
    expect(
      learnerRedirect(
        SessionPhase.ready,
        '/session',
        onboarded: true,
        returnTo: '/purchases/order-1',
      ),
      '/purchases/order-1',
    );
  });

  testWidgets('Hiệu ứng mở app rời đi mà vẫn giữ trang hiện tại', (
    tester,
  ) async {
    const page = Key('startup-page');
    await tester.pumpWidget(
      const MaterialApp(
        home: LaunchTransition(child: Scaffold(key: page)),
      ),
    );
    final originalPage = tester.element(find.byKey(page));
    expect(find.byType(BrandLogo), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(BrandLogo), findsNothing);
    expect(tester.element(find.byKey(page)), same(originalPage));
  });

  testWidgets('Bỏ qua hiệu ứng mở app khi bật giảm chuyển động', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: LaunchTransition(child: child!),
        ),
        home: const Scaffold(body: Text('Trang học')),
      ),
    );
    expect(find.byType(BrandLogo), findsNothing);
    expect(find.text('Trang học'), findsOneWidget);
  });

  testWidgets('Mũi tên của công cụ quay về trang đã mở công cụ', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (context, state, child) {
            final fallback = learningToolBackPath(state.uri);
            return Scaffold(
              appBar: AppBar(
                automaticallyImplyLeading: false,
                leading: fallback == null
                    ? null
                    : LearningToolBackButton(fallback: fallback),
              ),
              body: child,
            );
          },
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, _) => const Center(child: Text('Trang học')),
            ),
            for (final tool in studyTools)
              GoRoute(
                path: tool.$1,
                builder: (_, _) => Center(child: Text(tool.$2)),
              ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    for (final tool in studyTools) {
      final location = studyToolLocation(tool.$1);
      for (final push in [false, true]) {
        if (push) {
          router.push(location);
        } else {
          router.go(location);
        }
        await tester.pumpAndSettle();
        expect(find.text(tool.$2), findsOneWidget);
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        expect(find.text('Trang học'), findsOneWidget);
      }
    }

    router.go('/skills');
    await tester.pumpAndSettle();
    router.push('/skills/weekly');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Luyện kỹ năng'), findsOneWidget);

    router.go('/decks');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Quay lại'), findsNothing);

    expect(
      learningToolBackPath(Uri.parse('/skills/stories/story?from=study-tools')),
      isNull,
    );
  });
}
