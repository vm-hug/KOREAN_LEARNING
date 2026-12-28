import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learner/features/assistant/quiz_draft_page.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  testWidgets('Mở đề vừa tạo và cập nhật danh sách sau khi lưu', (
    tester,
  ) async {
    final api = _QuizApi();
    final router = GoRouter(
      initialLocation: '/quiz-drafts',
      routes: [
        GoRoute(
          path: '/quiz-drafts',
          builder: (_, _) => Scaffold(body: QuizDraftPage(api: api)),
        ),
        GoRoute(
          path: '/quiz-drafts/:id',
          builder: (_, state) => Scaffold(
            body: QuizDraftPracticePage(
              api: api,
              id: state.pathParameters['id']!,
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn một bộ thẻ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sở thích'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 câu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 câu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo đề nháp'));
    await tester.pumpAndSettle();

    expect(find.text('Đã chọn 0/1 câu'), findsOneWidget);
    expect(find.text('Đáp án mẫu'), findsNothing);
    await tester.tap(find.text('Lưu đề nháp'));
    await tester.pumpAndSettle();
    expect(find.text('Đã lưu đề'), findsOneWidget);
    await tester.tap(find.text('Tạo đề nháp'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, '1 câu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trên iPhone, vuốt mép trái từ đề nháp về màn công cụ', (
    tester,
  ) async {
    final api = _QuizApi();
    final router = GoRouter(
      initialLocation: '/quiz-drafts',
      routes: [
        ShellRoute(
          builder: (_, _, child) => Scaffold(
            appBar: AppBar(automaticallyImplyLeading: false),
            body: child,
          ),
          routes: [
            GoRoute(
              path: '/quiz-drafts',
              builder: (context, _) => SizedBox.expand(
                child: Center(
                  child: TextButton(
                    onPressed: () => context.push('/quiz-drafts/draft-id'),
                    child: const Text('Mở đề đã tạo'),
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/quiz-drafts/:id',
              builder: (_, _) =>
                  QuizDraftPracticePage(api: api, id: 'draft-id'),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: ThemeData(platform: TargetPlatform.iOS),
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở đề đã tạo'));
    await tester.pumpAndSettle();

    expect(find.text('Đã chọn 0/1 câu'), findsOneWidget);
    expect(find.text('Tạo đề nháp'), findsNothing);
    await tester.dragFrom(const Offset(2, 300), const Offset(700, 0));
    await tester.pumpAndSettle();
    expect(find.text('Mở đề đã tạo'), findsOneWidget);
  });
}

class _QuizApi extends Fake implements PlatformClient {
  bool saved = false;

  Json get draft => {
    'id': 'draft-id',
    'title': 'Sở thích',
    'saved': saved,
    'questions': [
      {
        'prompt': 'Từ nào nghĩa là đọc sách?',
        'options': ['독서', '축구', '수영', '여행'],
      },
    ],
  };

  @override
  Future<Json> get(String path, {Json? query}) async {
    if (path.endsWith('/usage')) return {'provider': 'demo', 'external': false};
    if (path.endsWith('/decks')) {
      return {
        'items': [
          {
            'id': 'deck-id',
            'title': 'Sở thích',
            'canStudy': true,
            'cardCount': 4,
          },
        ],
      };
    }
    if (path.endsWith('/draft-id')) return draft;
    return {
      'items': [
        if (saved) {'id': 'draft-id', 'title': 'Sở thích', 'count': 1},
      ],
      'total': saved ? 1 : 0,
      'size': 20,
    };
  }

  @override
  Future<Json> postWithLongTimeout(String path, Json data) async => draft;

  @override
  Future<Json> put(String path, Json data) async {
    saved = true;
    return draft;
  }
}
