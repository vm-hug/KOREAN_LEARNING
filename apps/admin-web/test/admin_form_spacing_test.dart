import 'package:admin/features/admin/commerce_page.dart';
import 'package:admin/features/admin/practice_content_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  testWidgets('Soạn truyện và TOPIK có khoảng cách giữa các trường', (
    tester,
  ) async {
    await _open(tester, PracticeContentPage(api: _FormApi(), isAdmin: true));
    await _tap(tester, 'Tạo truyện');
    _expectGap(tester, 'Tiêu đề', 'Chủ đề');
    _expectGap(tester, 'Chủ đề', 'Nguồn và quyền sử dụng nội dung');
    await _tap(tester, 'Hủy');

    await _tap(tester, 'Đề TOPIK');
    await _tap(tester, 'Tạo đề TOPIK');
    _expectGap(tester, 'Trình độ', 'Cấp đề');
    _expectGap(tester, 'Cấp đề', 'Thời lượng tính bằng phút');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Form tạo sản phẩm có khoảng cách giữa các trường', (
    tester,
  ) async {
    await _open(tester, CommercePage(api: _FormApi()));
    await _tap(tester, 'Tạo sản phẩm');
    _expectGap(tester, 'Bộ thẻ trả phí', 'Tên sản phẩm');
    _expectGap(tester, 'Tên sản phẩm', 'Giá theo đơn vị nhỏ nhất của tiền tệ');
    expect(tester.takeException(), isNull);
  });
}

Future<void> _open(WidgetTester tester, Widget page) async {
  await tester.binding.setSurfaceSize(const Size(410, 720));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: page)));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void _expectGap(WidgetTester tester, String first, String second) {
  Finder field(String label) => find.byWidgetPredicate(
    (widget) =>
        widget is InputDecorator && widget.decoration.labelText == label,
  );
  expect(
    tester.getRect(field(second)).top - tester.getRect(field(first)).bottom,
    greaterThanOrEqualTo(12),
  );
}

class _FormApi extends Fake implements PlatformClient {
  @override
  Future<Json> get(String path, {Json? query}) async => {
    'items': path.endsWith('/decks')
        ? [
            {'id': 'paid-demo', 'accessType': 'PAID', 'title': 'Bộ thẻ demo'},
          ]
        : [],
    'total': 0,
    'size': 20,
  };
}
