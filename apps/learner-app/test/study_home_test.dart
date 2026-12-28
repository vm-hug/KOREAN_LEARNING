import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learner/features/learning/study_home.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  for (final active in [true, false]) {
    testWidgets(
      active
          ? 'Trang học mở lại đúng phiên ôn đang dở'
          : 'Khi hết thẻ cần ôn, Trang học mở thư viện bộ thẻ',
      (tester) async {
        final api = _HomeApi(active: active);
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, _) => Scaffold(body: StudyHome(api: api)),
            ),
            GoRoute(
              path: '/study',
              builder: (_, state) =>
                  Text(state.uri.queryParameters['session']!),
            ),
            GoRoute(
              path: '/decks',
              builder: (_, state) => Text(state.uri.queryParameters['from']!),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.binding.setSurfaceSize(const Size(375, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp.router(routerConfig: router, theme: learningTheme()),
        );
        await tester.pumpAndSettle();

        expect(find.text('1 phút / 20 phút'), findsOneWidget);
        expect(find.text('4 ngày'), findsOneWidget);
        final action = find.text(active ? 'Tiếp tục phiên ôn' : 'Xem bộ thẻ');
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(
          find.text(active ? 'active-session' : 'study-tools'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}

class _HomeApi extends Fake implements PlatformClient {
  _HomeApi({required this.active});

  final bool active;

  @override
  Future<Json> get(String path, {Json? query}) async => switch (path) {
    '$learningApi/me/stats' => {
      'todayDurationSeconds': 60,
      'todayReviewed': 2,
      'dayMinutesGoal': 20,
      'streak': 4,
    },
    '$learningApi/review/queue' => {
      'activeSessionId': active ? 'active-session' : null,
      'dueCount': 0,
      'newCount': 0,
    },
    _ => throw StateError('GET không mong đợi: $path'),
  };
}
