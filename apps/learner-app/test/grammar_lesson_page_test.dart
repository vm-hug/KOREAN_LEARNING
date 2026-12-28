import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner/features/skills/skills_pages.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  testWidgets('Bài ngữ pháp hiện hoàn thành ngay khi API xác nhận', (
    tester,
  ) async {
    final api = _GrammarApi();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GrammarLessonPage(api: api, id: 'lesson-id'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final complete = find.text('Đánh dấu hoàn thành');
    await tester.ensureVisible(complete);
    await tester.tap(complete);
    await tester.pumpAndSettle();

    expect(find.text('Đã hoàn thành'), findsOneWidget);
    expect(find.text('Câu hỏi ví dụ'), findsOneWidget);
    expect(api.loads, 1);
    expect(tester.takeException(), isNull);
  });
}

class _GrammarApi extends Fake implements PlatformClient {
  int loads = 0;
  final lesson = <String, dynamic>{
    'title': 'Trợ từ',
    'level': 'BEGINNER',
    'topic': 'Trường học',
    'explanationVi': 'Chỉ đích đến.',
  };

  @override
  Future<Json> get(String path, {Json? query}) async {
    loads++;
    return {
      'lesson': lesson,
      'exercises': [
        {'id': 'exercise-id', 'prompt': 'Câu hỏi ví dụ'},
      ],
    };
  }

  @override
  Future<Json> post(String path, [Json? data]) async {
    expect(path, '/api/v1/grammar/lessons/lesson-id/complete');
    return {...lesson, 'completedAt': '2026-12-26T05:00:00Z'};
  }
}
