import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner/features/skills/writing_page.dart';
import 'package:platform_client/platform_client.dart';

const _canvas = ValueKey('writing-canvas');

void main() {
  testWidgets('Viết dọc bằng bút to, đóng ngoài vùng mờ và lưu đủ hai chữ', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _WritingApi();
    await _openPage(tester, api);

    await _tap(tester, find.text('Mở khung viết'));
    await _tap(tester, find.byTooltip('Mực hồng'));
    await _tap(tester, find.text('To'));
    await _draw(tester, kind: PointerDeviceKind.stylus);
    await tester.tapAt(const Offset(3, 3));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    final preview = find.byKey(const ValueKey('writing-preview-0'));
    await tester.ensureVisible(preview);
    expect(
      preview,
      paints..path(
        color: const Color(0xFFB62455),
        style: PaintingStyle.stroke,
          strokeWidth: (Paint()..strokeWidth = 64 * .027).strokeWidth,
      ),
    );
    expect(find.text('1/2 đã viết'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Lưu luyện viết');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await _tap(tester, find.byTooltip('Chữ tiếp theo'));
    await _tap(tester, find.text('Mở khung viết'));
    await _draw(tester);
    await _tap(tester, find.text('Xong'));
    expect(find.byKey(const ValueKey('writing-preview-1')), findsOneWidget);
    await _tap(tester, save);
    expect(api.attempt?['text'], '한글');
    expect(api.attempt?['characterCount'], 2);
    expect(find.text('Đã lưu luyện viết'), findsOneWidget);

    await _tap(tester, find.byTooltip('Viết lại chữ 한'));
    await _tap(tester, find.byTooltip('Hoàn tác nét'));
    await _tap(tester, find.text('Xong'));
    expect(preview, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nét kéo dọc không cuộn khung trên màn hình thấp', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(350, 440));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _openPage(tester, _WritingApi());
    await _tap(tester, find.text('Mở khung viết'));

    final dialogScroll = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(Scrollable),
      ),
    );
    expect(dialogScroll.position.maxScrollExtent, greaterThan(0));
    await tester.ensureVisible(find.byKey(_canvas));
    await tester.pumpAndSettle();
    final scrollBefore = dialogScroll.position.pixels;
    await _draw(tester, direction: -1);
    expect(dialogScroll.position.pixels, scrollBefore);
    await _tap(tester, find.byTooltip('Xóa hết nét'));
    await _tap(tester, find.text('Xong'));
    expect(find.text('Nét viết sẽ hiện ở đây.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openPage(WidgetTester tester, _WritingApi api) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: WritingPage(api: api)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _draw(
  WidgetTester tester, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
  int direction = 1,
}) async {
  final box = tester.getRect(find.byKey(_canvas));
  final gesture = await tester.startGesture(
    box.center - Offset(0, direction * box.height * .26),
    kind: kind,
  );
  await gesture.moveBy(Offset(0, direction * box.height * .2));
  await tester.pump();
  await gesture.moveBy(Offset(0, direction * box.height * .24));
  await gesture.up();
  await tester.pumpAndSettle();
}

class _WritingApi extends Fake implements PlatformClient {
  Json? attempt;

  @override
  Future<Json> get(String path, {Json? query}) async =>
      path.endsWith('/templates')
      ? {
          'texts': ['한글'],
        }
      : {'items': []};

  @override
  Future<Json> post(String path, [Json? data]) async {
    if (path != '/api/v1/writing/attempts') throw UnsupportedError(path);
    attempt = data;
    return {};
  }
}
