import 'dart:async';

import 'package:admin/features/admin/skill_content_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:platform_client/platform_client.dart';

const _grammar = '/api/v1/admin/grammar';
const _exercises = '/api/v1/admin/exercises';

void main() {
  testWidgets('Mục Ngữ pháp có form thêm và sửa riêng, giữ phiên bản khi sửa', (
    tester,
  ) async {
    final api = _SkillApi();
    await _open(tester, SkillSection.grammar, api);
    expect(api.reads, [_grammar]);
    expect(find.text('Tạo bài tập'), findsNothing);

    await _tap(tester, find.text('Tạo bài ngữ pháp'));
    final title = _field('Tiêu đề');
    final topic = _field('Chủ đề');
    expect(
      tester.getRect(topic).top - tester.getRect(title).bottom,
      greaterThanOrEqualTo(16),
    );
    await _enter(tester, 'Tiêu đề', 'Trợ từ chủ đề');
    await _enter(tester, 'Chủ đề', 'Trợ từ');
    await _enter(tester, 'Giải thích tiếng Việt', 'Đánh dấu chủ đề.');
    await _enter(tester, 'Ví dụ Hàn – Việt', '저는 학생이에요. | Tôi là học sinh.');
    await _tap(tester, find.text('Lưu'));
    expect(api.writes.single.path, _grammar);
    expect(api.writes.single.data['examples'], [
      {'korean': '저는 학생이에요.', 'vietnamese': 'Tôi là học sinh.'},
    ]);
    expect(find.text('Trợ từ chủ đề'), findsOneWidget);
    expect(api.reads, [_grammar]);

    await _tap(tester, _action('Trợ từ vị trí', 'Sửa'));
    expect(find.text('Sửa bài ngữ pháp'), findsOneWidget);
    await _enter(tester, 'Tiêu đề', 'Trợ từ vị trí mới');
    await _tap(tester, find.text('Lưu'));
    expect(api.writes.last.path, '$_grammar/lesson-id');
    expect(api.writes.last.data['title'], 'Trợ từ vị trí mới');
    expect(api.writes.last.data['version'], 3);
    expect(find.text('Trợ từ vị trí mới'), findsOneWidget);
    expect(find.text('Trợ từ vị trí'), findsNothing);
    expect(api.reads, [_grammar]);
  });

  testWidgets('Mục Bài tập cho chọn bài ngữ pháp liên kết trên màn hình hẹp', (
    tester,
  ) async {
    final api = _SkillApi();
    await _open(tester, SkillSection.exercises, api, width: 390);
    expect(api.reads, containsAll([_grammar, _exercises]));
    expect(find.text('Tạo bài ngữ pháp'), findsNothing);

    await _tap(tester, find.text('Tạo bài tập'));
    await _tap(tester, _dropdown('Loại bài tập'));
    await _tap(tester, find.text('Bài tập ngữ pháp'));
    expect(_dropdown('Trình độ'), findsNothing);
    await _tap(tester, _dropdown('Bài ngữ pháp'));
    await _tap(tester, find.text('Trợ từ vị trí'));
    await _enter(tester, 'Câu hỏi hoặc hướng dẫn', 'Điền từ còn thiếu.');
    await _enter(tester, 'Giải thích sau khi chấm', 'Đích đến dùng 에.');
    await _enter(tester, 'Đáp án tiếng Hàn', '학교에');
    await _tap(tester, find.text('Lưu'));

    expect(api.writes.single.path, _exercises);
    expect(api.writes.single.data['lessonId'], 'lesson-id');
    expect(api.writes.single.data['level'], 'INTERMEDIATE');
    expect(api.writes.single.data['acceptedTexts'], ['학교에']);
    expect(find.text('Điền từ còn thiếu.'), findsOneWidget);
    expect(api.reads.length, 2);

    await _tap(tester, _action('Xếp thành câu.', 'Sửa'));
    expect(find.text('Sửa bài tập'), findsOneWidget);
    await _enter(tester, 'Giải thích sau khi chấm', 'Động từ đi với nơi đến.');
    await _tap(tester, find.text('Lưu'));
    expect(api.writes.last.path, '$_exercises/exercise-id');
    expect(api.writes.last.data['version'], 2);
    expect(api.writes.last.data['acceptedOrders'], [
      ['t2', 't1'],
    ]);
    expect(api.reads.length, 2);
    await _tap(tester, _action('Điền từ còn thiếu.', 'Xuất bản'));
    expect(_action('Điền từ còn thiếu.', 'Đưa về nháp'), findsOneWidget);
    expect(api.patches.single.path, '$_exercises/new-exercise/status');
    expect(api.reads.length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ngữ pháp đổi trạng thái ngay và tự đồng bộ khi phiên bản cũ', (
    tester,
  ) async {
    final api = _SkillApi();
    await _open(tester, SkillSection.grammar, api);
    api.publishFailure = ClientFailure(
      'Hãy xuất bản ít nhất một bài tập trước khi xuất bản bài ngữ pháp.',
      code: 'SKILL_INVALID',
      status: 422,
    );
    await _tap(tester, _action('Trợ từ vị trí', 'Xuất bản'));
    expect(
      find.textContaining('Hãy xuất bản ít nhất một bài tập'),
      findsOneWidget,
    );
    expect(find.text('Trợ từ vị trí'), findsOneWidget);

    api.lesson['version'] = 4;
    await _tap(tester, _action('Trợ từ vị trí', 'Xuất bản'));
    expect(find.textContaining('Danh sách đã cập nhật'), findsOneWidget);
    expect(api.reads, [_grammar, _grammar]);
    expect(api.patches.last.data['version'], 3);

    final response = Completer<Json>();
    api.publishResponse = response;
    await tester.tap(_action('Trợ từ vị trí', 'Xuất bản'));
    await tester.pump();
    expect(find.text('Trợ từ vị trí'), findsOneWidget);
    final publish = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Xuất bản'),
    );
    expect(publish.onPressed, isNull);
    response.complete({...api.lesson, 'status': 'PUBLISHED', 'version': 5});
    await tester.pumpAndSettle();
    expect(_action('Trợ từ vị trí', 'Đưa về nháp'), findsOneWidget);
    expect(api.patches.last.data['version'], 4);
    expect(api.reads, [_grammar, _grammar]);
    expect(find.textContaining('Danh sách đã cập nhật'), findsNothing);
  });

  testWidgets(
    'Mục nghe chép chỉ hiện bài nghe và yêu cầu audio trước khi xuất bản',
    (tester) async {
      final api = _SkillApi();
      await _open(tester, SkillSection.listening, api);
      expect(api.reads, [_exercises]);
      expect(find.text('Nghe rồi chép lại.'), findsOneWidget);
      expect(find.text('Xếp thành câu.'), findsNothing);

      await _tap(tester, find.text('Tạo bài nghe'));
      expect(_dropdown('Loại bài tập'), findsNothing);
      expect(_field('Thẻ xếp câu'), findsNothing);
      await _enter(tester, 'Câu hỏi hoặc hướng dẫn', 'Nghe lời chào.');
      await _enter(tester, 'Giải thích sau khi chấm', 'Lời chào lịch sự.');
      await _enter(tester, 'Đáp án tiếng Hàn', '안녕하세요');
      await _tap(tester, find.text('Lưu'));

      expect(api.writes.single.path, _exercises);
      expect(api.writes.single.data['skill'], 'LISTENING');
      expect(api.writes.single.data['acceptedTexts'], ['안녕하세요']);
      expect(find.text('Nghe lời chào.'), findsOneWidget);
      expect(_action('Nghe lời chào.', 'Tải WAV'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.ancestor(
                of: _action('Nghe lời chào.', 'Xuất bản'),
                matching: find.byType(TextButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(api.reads, [_exercises]);
    },
  );

  testWidgets('Mục xếp câu chỉ hiện bài xếp câu và lưu đúng thứ tự thẻ', (
    tester,
  ) async {
    final api = _SkillApi();
    await _open(tester, SkillSection.sentence, api);
    expect(api.reads, [_exercises]);
    expect(find.text('Xếp thành câu.'), findsOneWidget);
    expect(find.text('Nghe rồi chép lại.'), findsNothing);

    await _tap(tester, find.text('Tạo bài xếp câu'));
    expect(_dropdown('Loại bài tập'), findsNothing);
    expect(_field('Đáp án tiếng Hàn'), findsNothing);
    await _enter(tester, 'Câu hỏi hoặc hướng dẫn', 'Tôi đi đến trường.');
    await _enter(tester, 'Giải thích sau khi chấm', 'Động từ đứng cuối.');
    await _enter(tester, 'Thẻ xếp câu', '가요 | 학교에 | 저는');
    await _enter(tester, 'Thứ tự chấp nhận', '3 2 1');
    await _tap(tester, find.text('Lưu'));

    expect(api.writes.single.data['skill'], 'SENTENCE');
    expect(api.writes.single.data['acceptedOrders'], [
      ['t3', 't2', 't1'],
    ]);
    expect(find.text('Tôi đi đến trường.'), findsOneWidget);
    expect(_action('Tôi đi đến trường.', 'Tải WAV'), findsNothing);
    await _tap(tester, _action('Tôi đi đến trường.', 'Xuất bản'));
    expect(_action('Tôi đi đến trường.', 'Đưa về nháp'), findsOneWidget);
  });
}

Finder _action(String title, String label) => find.descendant(
  of: find.widgetWithText(ListTile, title),
  matching: find.text(label),
);

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Finder _dropdown(String label) =>
    find.widgetWithText(DropdownButtonFormField<String>, label);

Future<void> _open(
  WidgetTester tester,
  SkillSection section,
  _SkillApi api, {
  double width = 960,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 850));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SkillContentPage(api: api, isAdmin: true, section: section),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String text) async {
  final target = _field(label);
  await tester.ensureVisible(target);
  await tester.enterText(target, text);
  await tester.pumpAndSettle();
}

class _SkillApi extends Fake implements PlatformClient {
  final reads = <String>[];
  final writes = <({String path, Json data})>[];
  final patches = <({String path, Json data})>[];
  ClientFailure? publishFailure;
  Completer<Json>? publishResponse;

  final Json lesson = {
    'id': 'lesson-id',
    'title': 'Trợ từ vị trí',
    'topic': 'Trợ từ',
    'level': 'INTERMEDIATE',
    'explanationVi': 'Đích đến dùng 에.',
    'examples': [
      {'korean': '학교에 가요.', 'vietnamese': 'Tôi đi đến trường.'},
    ],
    'relatedWords': ['학교'],
    'status': 'DRAFT',
    'version': 3,
  };

  @override
  Future<List<Json>> getList(String path, {Json? query}) async {
    reads.add(path);
    if (path == _grammar) {
      return [
        {...lesson},
      ];
    }
    if (path == _exercises) {
      return [
        {
          'exercise': {
            'id': 'exercise-id',
            'skill': 'SENTENCE',
            'level': 'BEGINNER',
            'prompt': 'Xếp thành câu.',
            'tokens': [
              {'id': 'first', 'text': '가요'},
              {'id': 'second', 'text': '학교에'},
            ],
            'version': 2,
          },
          'acceptedOrders': [
            ['second', 'first'],
          ],
          'acceptedTexts': [],
          'explanation': 'Đặt động từ ở cuối.',
          'status': 'DRAFT',
        },
        _exerciseResponse(
          'listening-id',
          {
            'skill': 'LISTENING',
            'level': 'BEGINNER',
            'prompt': 'Nghe rồi chép lại.',
            'explanation': 'Chào hỏi lịch sự.',
            'acceptedTexts': ['안녕하세요'],
            'acceptedOrders': [],
            'tokens': [],
            'audioAvailable': false,
          },
          'DRAFT',
          1,
        ),
      ];
    }
    throw UnsupportedError(path);
  }

  @override
  Future<Json> post(String path, [Json? data]) async {
    writes.add((path: path, data: data!));
    if (path == _grammar) {
      return {...data, 'id': 'new-lesson', 'status': 'DRAFT', 'version': 1};
    }
    return _exerciseResponse('new-exercise', data, 'DRAFT', 1);
  }

  @override
  Future<Json> put(String path, Json data) async {
    writes.add((path: path, data: data));
    if (path.startsWith('$_grammar/')) {
      return {...data, 'id': 'lesson-id', 'status': 'DRAFT', 'version': 4};
    }
    return _exerciseResponse('exercise-id', data, 'DRAFT', 3);
  }

  @override
  Future<Json> patch(String path, Json data) async {
    patches.add((path: path, data: data));
    if (publishFailure case final failure?) {
      publishFailure = null;
      throw failure;
    }
    if (path.startsWith('$_grammar/')) {
      if (data['version'] != lesson['version']) {
        throw ClientFailure(
          'Nội dung đã thay đổi.',
          status: 409,
          code: 'SKILL_CHANGED',
        );
      }
      return publishResponse!.future;
    }
    return _exerciseResponse(
      'new-exercise',
      writes.first.data,
      data['status'] as String,
      2,
    );
  }

  Json _exerciseResponse(String id, Json data, String status, int version) => {
    'exercise': {...data, 'id': id, 'version': version},
    'explanation': data['explanation'],
    'acceptedOrders': data['acceptedOrders'],
    'acceptedTexts': data['acceptedTexts'],
    'status': status,
  };
}
