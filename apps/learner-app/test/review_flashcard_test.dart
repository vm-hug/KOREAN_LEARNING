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
}
