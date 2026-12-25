import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner/app/launch_transition.dart';
import 'package:learner/app/learner_app.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  test('Hồ sơ cần đăng nhập và hoàn tất thiết lập', () {
    expect(learnerRedirect(SessionPhase.checking, '/profile'), '/session');
    expect(learnerRedirect(SessionPhase.signedOut, '/profile'), '/login');
    expect(learnerRedirect(SessionPhase.ready, '/profile'), '/onboarding');
    expect(
      learnerRedirect(SessionPhase.ready, '/onboarding', onboarded: true),
      '/home',
    );
    expect(
      learnerRedirect(SessionPhase.ready, '/profile', onboarded: true),
      isNull,
    );
  });

  testWidgets('Hiệu ứng mở app rời đi mà vẫn giữ trang hiện tại', (
    tester,
  ) async {
    const page = Key('startup-page');
    await tester.pumpWidget(
      const MaterialApp(
        home: LaunchTransition(child: Scaffold(key: page)),
      ),
    );
    final originalPage = tester.element(find.byKey(page));
    expect(find.byType(BrandLogo), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(BrandLogo), findsNothing);
    expect(tester.element(find.byKey(page)), same(originalPage));
  });

  testWidgets('Bỏ qua hiệu ứng mở app khi bật giảm chuyển động', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: LaunchTransition(child: child!),
        ),
        home: const Scaffold(body: Text('Trang học')),
      ),
    );
    expect(find.byType(BrandLogo), findsNothing);
    expect(find.text('Trang học'), findsOneWidget);
  });
}
