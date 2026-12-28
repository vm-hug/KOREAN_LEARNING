import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:platform_client/platform_client.dart';

const _decks = '$learningApi/admin/decks';
const _deck = '$_decks/demo';

void main() {
  testWidgets('Lưu bộ trả phí rồi thêm thẻ xem thử vẫn mở được chi tiết', (
    tester,
  ) async {
    final api = _DeckApi();
    final navigator = GlobalKey<NavigatorState>();
    await tester.binding.setSurfaceSize(const Size(1100, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(
          body: DeckLibraryPage(
            api: api,
            staffRole: 'ADMIN',
            openDeck: (id) => navigator.currentState!.push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  body: DeckDetailPage(
                    api: api,
                    id: id,
                    staffRole: 'ADMIN',
                    goBack: () => navigator.currentState!.pop(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _tap(tester, 'Tạo bộ thẻ');
    await _enter(tester, 'Tên bộ thẻ', 'Giới thiệu bản thân');
    await _tap(tester, 'Miễn phí');
    await _tap(tester, 'Trả phí · xem thử');
    await _tap(tester, 'Lưu');
    expect(tester.takeException(), isNull);
    expect(api.deck['accessType'], 'PAID');
    expect(find.text('Giới thiệu bản thân'), findsOneWidget);

    await _tap(tester, 'Thêm thẻ');
    await _tap(tester, 'Thẻ tự nhập');
    await _enter(tester, 'Mặt trước', '이름');
    await _enter(tester, 'Mặt sau', 'tên');
    await _tap(tester, 'Cho xem thử');
    await _tap(tester, 'Lưu');
    expect(tester.takeException(), isNull);
    expect(find.text('이름'), findsOneWidget);
    expect(api.cards.single['preview'], true);
  });
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final target = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

class _DeckApi extends Fake implements PlatformClient {
  Json deck = {};
  final cards = <Json>[];

  @override
  Future<List<Json>> getList(String path, {Json? query}) async =>
      switch (path) {
        '$learningApi/categories' => [],
        '$_deck/cards' => cards,
        _ => throw StateError('GET không mong đợi: $path'),
      };

  @override
  Future<Json> get(String path, {Json? query}) async => switch (path) {
    _decks => {'items': [], 'page': 0, 'size': 20, 'total': 0},
    _deck => deck,
    _ => throw StateError('GET không mong đợi: $path'),
  };

  @override
  Future<Json> post(String path, [Json? data]) async {
    switch (path) {
      case _decks:
        return deck = {
          ...data!,
          'id': 'demo',
          'status': 'DRAFT',
          'editable': true,
        };
      case '$_deck/cards':
        final card = {...data!, 'id': 'card'};
        cards.add(card);
        return card;
      default:
        throw StateError('POST không mong đợi: $path');
    }
  }
}
