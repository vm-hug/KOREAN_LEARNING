import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner/features/commerce/purchase_pages.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  testWidgets(
    'Đơn VNPay Sandbox tự xác nhận lại khi ứng dụng quay lại nền trước',
    (tester) async {
      final api = _VnPayOrderApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PurchaseOrderPage(api: api, id: 'order-1'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Mở VNPay Sandbox'), findsOneWidget);
      expect(find.text('Chờ thanh toán'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      expect(api.getCalls, 2);
      expect(api.verifyCalls, 1);
      expect(api.lastPostPath, '/api/v1/payments/verify');
      expect(find.text('Đã thanh toán'), findsOneWidget);
      expect(find.text('Mở bộ thẻ'), findsOneWidget);
      expect(find.text('Mở VNPay Sandbox'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đơn đã PAID từ return URL cập nhật ngay khi quay lại app mà không cần gọi verify',
    (tester) async {
      final api = _VnPayOrderApi(statusAfterFirstGet: 'PAID');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PurchaseOrderPage(api: api, id: 'order-3'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Chờ thanh toán'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      expect(api.verifyCalls, 0);
      expect(find.text('Đã thanh toán'), findsOneWidget);
      expect(find.text('Mở bộ thẻ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Đơn VNPay đã hủy hiển thị nút Thử mua lại', (tester) async {
    final api = _VnPayOrderApi(initialStatus: 'CANCELED');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PurchaseOrderPage(api: api, id: 'order-2'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Đã hủy'), findsOneWidget);
    expect(find.text('Thử mua lại'), findsOneWidget);
    expect(find.text('Mở VNPay Sandbox'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _VnPayOrderApi extends Fake implements PlatformClient {
  _VnPayOrderApi({this.initialStatus = 'PENDING', this.statusAfterFirstGet});

  final String initialStatus;
  final String? statusAfterFirstGet;
  int getCalls = 0;
  int verifyCalls = 0;
  String? lastPostPath;

  Json _order(String status) => {
    'id': 'order-1',
    'deckId': 'deck-1',
    'productName': 'TOPIK I Cốt lõi',
    'provider': 'VNPAY_SANDBOX',
    'amountMinor': 49000,
    'currency': 'VND',
    'status': status,
    'demoCheckoutAvailable': false,
    'checkoutUrl': status == 'PENDING'
        ? 'https://sandbox.vnpayment.vn/paymentv2/vpcpay.html?vnp_TmnCode=IMYG9SN7'
        : null,
  };

  @override
  Future<Json> get(String path, {Json? query}) async {
    getCalls++;
    if (getCalls > 1 && statusAfterFirstGet != null) {
      return _order(statusAfterFirstGet!);
    }
    return _order(initialStatus);
  }

  @override
  Future<Json> post(String path, [Json? data]) async {
    verifyCalls++;
    lastPostPath = path;
    return _order('PAID');
  }
}
