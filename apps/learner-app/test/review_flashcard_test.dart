import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner/features/learning/review_flashcard.dart';

const _channel = MethodChannel('flutter_tts');

Widget _flashcard(String direction, VoidCallback onFlip) => MaterialApp(
  home: Scaffold(
    body: ReviewFlashcard(
      card: {
        'direction': direction,
        'front': direction == 'KO_VI' ? '학교' : 'trường học',
        'back': direction == 'KO_VI' ? 'trường học' : '학교',
      },
      flipped: false,
      onFlip: onFlip,
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  testWidgets('Nút loa đọc tiếng Hàn ở cả hai chiều mà không lật thẻ', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return call.method == 'isLanguageAvailable' ? true : 1;
    });

    var flips = 0;
    for (final direction in ['KO_VI', 'VI_KO']) {
      await tester.pumpWidget(_flashcard(direction, () => flips++));
      expect(
        find.text(direction == 'KO_VI' ? '학교' : 'trường học'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Phát âm tiếng Hàn'));
      await tester.pumpAndSettle();
      expect(
        calls.where((call) => call.method == 'setLanguage').last.arguments,
        'ko-KR',
      );
      expect(
        calls.where((call) => call.method == 'speak').last.arguments,
        '학교',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
    expect(flips, 0);
    expect(calls.where((call) => call.method == 'speak'), hasLength(2));
    expect(calls.where((call) => call.method == 'stop'), hasLength(2));
  });

  testWidgets('Thiếu giọng tiếng Hàn vẫn có thể lật và ôn thẻ', (tester) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return false;
    });
    var flips = 0;
    await tester.pumpWidget(_flashcard('KO_VI', () => flips++));
    await tester.tap(find.byTooltip('Phát âm tiếng Hàn'));
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa có giọng tiếng Hàn'), findsOneWidget);
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
    await tester.tap(find.text('학교'));
    expect(flips, 1);
  });

  testWidgets('Thẻ xoay sang mặt nghĩa có ví dụ tô màu và giữ chiều cao', (
    tester,
  ) async {
    var flipped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ReviewFlashcard(
              card: const {
                'direction': 'KO_VI',
                'front': '책장',
                'back': 'kệ sách',
                'romanization': 'chaek-jang',
                'exampleKo': '📚 책장에 넣어요.',
                'exampleVi': 'Đặt lên kệ sách.',
                'exampleHighlightStart': 3,
                'exampleHighlightEnd': 5,
              },
              flipped: flipped,
              onFlip: () => setState(() => flipped = !flipped),
            ),
          ),
        ),
      ),
    );
    expect(find.text('chaek-jang'), findsOneWidget);
    expect(find.text('kệ sách'), findsNothing);
    final size = tester.getSize(find.byType(Card));
    await tester.tap(find.text('책장'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final transform = tester.widget<Transform>(
      find
          .ancestor(of: find.byType(Card), matching: find.byType(Transform))
          .first,
    );
    expect(transform.transform.entry(0, 2).abs(), greaterThan(0.01));
    await tester.pumpAndSettle();
    expect(find.text('kệ sách'), findsOneWidget);
    expect(find.text('chaek-jang'), findsNothing);
    expect(tester.getSize(find.byType(Card)), size);
    final example = tester.widget<Text>(find.text('📚 책장에 넣어요.'));
    final phrase = (example.textSpan! as TextSpan).children![1] as TextSpan;
    expect(phrase.text, '책장');
    expect(phrase.style?.fontWeight, FontWeight.w700);
  });
}
