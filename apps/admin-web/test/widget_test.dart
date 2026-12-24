import 'package:admin/app/admin_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  test('Chỉ quản trị viên vào danh sách tài khoản và nhật ký', () {
    expect(
      adminRedirect(SessionPhase.signedOut, '/users', isAdmin: false),
      '/login',
    );
    expect(
      adminRedirect(SessionPhase.failed, '/audit', isAdmin: false),
      '/session',
    );
    expect(
      adminRedirect(SessionPhase.ready, '/users', isAdmin: false),
      '/dashboard',
    );
    expect(
      adminRedirect(SessionPhase.ready, '/audit', isAdmin: false),
      '/dashboard',
    );
    expect(adminRedirect(SessionPhase.ready, '/users', isAdmin: true), isNull);
  });

  testWidgets('Phiên bị từ chối thay spinner bằng thông báo lỗi', (
    tester,
  ) async {
    final session = _GateSession();
    await tester.pumpWidget(MaterialApp(home: SessionGate(session: session)));
    expect(find.text('Đang tải phiên đăng nhập'), findsOneWidget);

    session.deny();
    await tester.pump();

    expect(find.text('Cần tài khoản nhân viên.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}

class _GateSession extends ChangeNotifier implements SessionController {
  @override
  SessionPhase phase = SessionPhase.checking;

  @override
  String? error;

  void deny() {
    error = 'Cần tài khoản nhân viên.';
    phase = SessionPhase.failed;
    notifyListeners();
  }

  @override
  Future<void> retry() async {}

  @override
  Future<void> signOut() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
