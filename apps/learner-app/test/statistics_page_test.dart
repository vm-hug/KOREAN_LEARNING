import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner/features/learning/statistics_page.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  testWidgets('Tiến độ đổi kỳ và xem được cả ngày có lượt ôn lẫn ngày trống', (
    tester,
  ) async {
    final api = _StatisticsApi();
    await tester.binding.setSurfaceSize(const Size(390, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: learningTheme(brightness: Brightness.dark),
        home: Scaffold(body: StatisticsPage(api: api)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5 phút / 20 phút'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(api.requested, ['WEEK']);

    final emptyDay = find.bySemanticsLabel('Ngày 22/12/2026, 0 lượt ôn');
    await tester.drag(find.byType(ListView), const Offset(0, -480));
    await tester.pumpAndSettle();
    await tester.tap(emptyDay);
    await tester.pumpAndSettle();
    expect(find.text('22/12/2026 · 0 lượt ôn'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 480));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tháng'));
    await tester.pumpAndSettle();
    expect(api.requested, ['WEEK', 'MONTH']);
    expect(
      find.text('1/12/2026 – 26/12/2026 · Asia/Ho_Chi_Minh'),
      findsOneWidget,
    );

    await tester.tap(find.text('Ngày'));
    await tester.pumpAndSettle();
    expect(api.requested, ['WEEK', 'MONTH', 'DAY']);
    await tester.drag(find.byType(ListView), const Offset(0, -480));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lượt ôn trong khoảng này.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _StatisticsApi extends Fake implements PlatformClient {
  final requested = <String>[];

  @override
  Future<Json> get(String path, {Json? query}) async {
    expect(path, '$learningApi/me/stats');
    final period = query!['period'] as String;
    requested.add(period);
    return {
      'from': switch (period) {
        'DAY' => '2026-12-26',
        'MONTH' => '2026-12-01',
        _ => '2026-12-21',
      },
      'to': '2026-12-26',
      'timezone': 'Asia/Ho_Chi_Minh',
      'dayMinutesGoal': 20,
      'todayDurationSeconds': period == 'DAY' ? 0 : 300,
      'remembered': 3,
      'streak': 1,
      'days': [
        if (period != 'DAY')
          {
            'date': '2026-12-26',
            'reviewed': 5,
            'remembered': 4,
            'missed': 1,
            'sessions': 2,
            'durationSeconds': 300,
          },
      ],
    };
  }
}
