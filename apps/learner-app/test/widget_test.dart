import 'package:flutter_test/flutter_test.dart';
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
}
