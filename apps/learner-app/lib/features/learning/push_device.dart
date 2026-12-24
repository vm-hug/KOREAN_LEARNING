import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:platform_client/platform_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PushDevice {
  PushDevice(this.api);
  final PlatformClient api;
  final preferences = SharedPreferencesAsync();
  static const _vapid = String.fromEnvironment('FIREBASE_WEB_PUSH_VAPID_KEY');
  Future<void>? _restoring;

  bool get available =>
      !AppConfig.usesEmulator &&
      (kIsWeb
          ? _vapid.isNotEmpty
          : defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS);

  String? get _storageKey {
    final user = api.auth.currentUser;
    return user == null ? null : 'study-push.${user.uid}';
  }

  Future<bool> get registered async {
    final key = _storageKey;
    return key != null && await preferences.getString(key) != null;
  }

  Stream<String> get webReminders async* {
    if (!kIsWeb || !available) return;
    final key = _storageKey;
    if (key != null && await registered && key == _storageKey) {
      _restoring ??= _restoreWebRegistration(key).whenComplete(() {
        _restoring = null;
      });
      unawaited(_restoring);
    }
    yield* FirebaseMessaging.onMessage
        .where((message) => message.data['type'] == 'STUDY_REMINDER')
        .asyncExpand((message) async* {
          final key = _storageKey;
          if (key != null && await registered && key == _storageKey) {
            yield message.notification?.title ?? 'Đến giờ học tiếng Hàn';
          }
        });
  }

  Future<void> _restoreWebRegistration(String key) async {
    try {
      final messaging = FirebaseMessaging.instance;
      if (!await messaging.isSupported() ||
          (await messaging.getNotificationSettings()).authorizationStatus !=
              AuthorizationStatus.authorized ||
          key != _storageKey) {
        return;
      }
      await _registerDevice(messaging, key);
    } on Exception catch (error) {
      debugPrint(
        'Could not refresh web push registration: ${error.runtimeType}',
      );
    }
  }

  Future<void> enable() async {
    final key = _storageKey;
    if (!available || key == null) {
      throw ClientFailure(
        'Thiết bị này chưa được cấu hình Firebase Cloud Messaging.',
      );
    }
    final messaging = FirebaseMessaging.instance;
    if (!await messaging.isSupported()) {
      throw ClientFailure('Trình duyệt này chưa hỗ trợ thông báo đẩy.');
    }
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      throw ClientFailure(
        'Bạn có thể cấp quyền thông báo trong cài đặt của thiết bị.',
      );
    }
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        await messaging.getAPNSToken() == null) {
      throw ClientFailure(
        'APNs chưa sẵn sàng. Kiểm tra cấu hình iOS rồi thử lại.',
      );
    }
    await _registerDevice(messaging, key);
  }

  Future<void> _registerDevice(FirebaseMessaging messaging, String key) async {
    final fid = await _installationId(messaging);
    if (key != _storageKey) throw ClientFailure('Phiên đăng nhập đã thay đổi.');
    final result = await api.post('$learningApi/me/devices', {
      'fid': fid,
      'platform': kIsWeb
          ? 'WEB'
          : defaultTargetPlatform == TargetPlatform.android
          ? 'ANDROID'
          : 'IOS',
    });
    await preferences.setString(key, result['id'] as String);
  }

  Future<String> _installationId(FirebaseMessaging messaging) async {
    final registration = Completer<String>();
    final listener = messaging.onRegistered.listen(
      (fid) {
        if (!registration.isCompleted) registration.complete(fid);
      },
      onError: (Object error, StackTrace trace) {
        if (!registration.isCompleted) registration.completeError(error, trace);
      },
    );
    try {
      final results = await Future.wait<Object?>([
        registration.future.timeout(const Duration(seconds: 15)),
        messaging.register(vapidKey: kIsWeb ? _vapid : null),
      ], eagerError: true);
      return results.first as String;
    } finally {
      await listener.cancel();
    }
  }

  Future<void> disable() async {
    final key = _storageKey;
    if (key == null) return;
    await _restoring;
    final id = await preferences.getString(key);
    if (id == null) return;
    if (key != _storageKey) throw ClientFailure('Phiên đăng nhập đã thay đổi.');
    await api.delete('$learningApi/me/devices/$id');
    await preferences.remove(key);
    if (available) {
      // The server has stopped selecting this installation for reminders.
      try {
        await FirebaseMessaging.instance.unregister();
      } on Exception {
        // Native registration can already have been removed.
      }
    }
  }

  Future<void> signOut(SessionController session) async {
    try {
      await disable();
    } finally {
      await session.signOut();
    }
  }
}
