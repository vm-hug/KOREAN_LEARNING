import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class AppConfig {
  static const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _api = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8080',
  );
  static const _androidApi = String.fromEnvironment('ANDROID_API_BASE_URL');
  static const _emulator = String.fromEnvironment('AUTH_EMULATOR_HOST');
  static const _androidEmulator = String.fromEnvironment(
    'ANDROID_AUTH_EMULATOR_HOST',
  );

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get usesEmulator => _emulator.isNotEmpty;

  static const supportsGoogleSignIn = kIsWeb;

  static String get apiUrl {
    if (_isAndroid && _androidApi.isNotEmpty) {
      return _androidApi;
    }
    final uri = Uri.parse(_api);
    return _isAndroid && _loopback(uri.host)
        ? uri.replace(host: '10.0.2.2').toString()
        : _api;
  }

  static Future<FirebaseAuth> initializeAuth() async {
    if (_project.isEmpty) {
      throw StateError(
        'Thiếu FIREBASE_PROJECT_ID. Hãy chạy app qua scripts/run-flutter.sh.',
      );
    }
    if (usesEmulator && !_project.startsWith('demo-')) {
      throw StateError('Auth Emulator yêu cầu project ID bắt đầu bằng demo-.');
    }

    final app = usesEmulator
        ? await Firebase.initializeApp(demoProjectId: _project)
        : await Firebase.initializeApp(options: _options);
    final auth = FirebaseAuth.instanceFor(app: app);
    if (usesEmulator) {
      final address = _isAndroid && _androidEmulator.isNotEmpty
          ? _androidEmulator
          : _emulator;
      final endpoint = Uri.parse('http://$address');
      final host = _isAndroid && _loopback(endpoint.host)
          ? '10.0.2.2'
          : endpoint.host;
      await auth.useAuthEmulator(
        host,
        endpoint.port,
        automaticHostMapping: false,
      );
    }
    await auth.setLanguageCode('vi');
    return auth;
  }

  static FirebaseOptions get _options {
    final (apiKey, appId) = kIsWeb
        ? (
            const String.fromEnvironment('FIREBASE_WEB_API_KEY'),
            const String.fromEnvironment('FIREBASE_WEB_APP_ID'),
          )
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => (
              const String.fromEnvironment('FIREBASE_ANDROID_API_KEY'),
              const String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
            ),
            TargetPlatform.iOS => (
              const String.fromEnvironment('FIREBASE_IOS_API_KEY'),
              const String.fromEnvironment('FIREBASE_IOS_APP_ID'),
            ),
            _ => throw UnsupportedError(
              'Nền tảng này chưa được cấu hình Firebase.',
            ),
          };
    const sender = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
    const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
    if (apiKey.isEmpty || appId.isEmpty || sender.isEmpty) {
      throw StateError(
        'Thiếu API key, App ID hoặc Messaging Sender ID của Firebase cho nền tảng này.',
      );
    }
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: sender,
      projectId: _project,
      authDomain: kIsWeb
          ? authDomain.isEmpty
                ? '$_project.firebaseapp.com'
                : authDomain
          : null,
      iosBundleId: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? 'com.koreanlearning.learner'
          : null,
    );
  }

  static bool _loopback(String host) =>
      host == 'localhost' || host == '127.0.0.1';
}
