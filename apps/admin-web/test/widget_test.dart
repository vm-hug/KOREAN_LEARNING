import 'package:admin/app/admin_app.dart';
import 'package:admin/features/admin/dashboard_page.dart';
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

  testWidgets('Dashboard đổi kỳ báo cáo và hiển thị dữ liệu theo ngày', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1250, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _DashboardApi();
    final session = _DashboardSession(api);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Dashboard(session: session)),
      ),
    );
    await tester.pumpAndSettle();

    expect(api.requestedDays, [7]);
    expect(find.text('Tổng quan học tập'), findsOneWidget);
    expect(find.text('Học viên kiểm thử'), findsOneWidget);
    expect(find.text('1/7 ngày · 10 phút/ngày'), findsOneWidget);

    await tester.tap(find.text('Hôm nay'));
    await tester.pumpAndSettle();
    expect(api.requestedDays, [7, 1]);
    expect(find.text('1/1 ngày · 10 phút/ngày'), findsOneWidget);
    expect(find.text('2 lượt nộp bài'), findsOneWidget);
    expect(tester.takeException(), isNull);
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

class _DashboardSession extends _GateSession {
  _DashboardSession(this._api);

  final _DashboardApi _api;

  @override
  PlatformClient get api => _api;

  @override
  Map<String, dynamic> get profile => {'role': 'ADMIN'};
}

class _DashboardApi implements PlatformClient {
  final requestedDays = <int>[];

  @override
  Future<Json> get(String path, {Map<String, dynamic>? query}) async {
    if (!path.endsWith('/dashboard')) return {'total': 1};
    final days = query!['days'] as int;
    requestedDays.add(days);
    Json activity(String date) => {
      'date': date,
      'activeLearners': 1,
      'learnersMeetingGoal': 1,
      'studySeconds': 600,
      'reviews': 5,
      'submissions': 2,
    };
    return {
      'timezone': 'Asia/Ho_Chi_Minh',
      'from': '2026-12-${26 - days}',
      'to': '2026-12-25',
      'overview': {
        ...activity('2026-12-25'),
        'activeLearnerDays': 1,
        'goalLearnerDays': 1,
      },
      'days': [
        for (int day = 26 - days; day <= 25; day++) activity('2026-12-$day'),
      ],
      'ranking': {
        'items': [
          {
            'displayName': 'Học viên kiểm thử',
            'dailyMinutesGoal': 10,
            'activeDays': 1,
            'goalDays': 1,
            'studySeconds': 600,
            'reviews': 5,
            'submissions': 2,
          },
        ],
        'page': 0,
        'size': 10,
        'total': 1,
      },
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
