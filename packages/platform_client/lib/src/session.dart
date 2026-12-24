import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';

enum SessionPhase { checking, signedOut, ready, failed }

class SessionController extends ChangeNotifier {
  SessionController(this.api, {this.staffPortal = false}) {
    _subscription = api.auth.authStateChanges().listen(_load, onError: _fail);
  }

  final PlatformClient api;
  final bool staffPortal;
  late final StreamSubscription<User?> _subscription;
  SessionPhase phase = SessionPhase.checking;
  Map<String, dynamic>? profile;
  String? error;
  int _generation = 0;

  Future<void> retry() => _load(api.auth.currentUser);

  Future<void> _load(User? user) async {
    final generation = ++_generation;
    profile = null;
    error = null;
    if (user == null) {
      phase = SessionPhase.signedOut;
      notifyListeners();
      return;
    }
    phase = SessionPhase.checking;
    notifyListeners();
    try {
      final synced = await api.syncAccount();
      if (staffPortal) {
        try {
          await api.get('/api/v1/admin/session');
        } on ClientFailure catch (failure) {
          if (failure.status == 403) {
            throw ClientFailure(
              'Cần tài khoản nhân viên đã xác minh email để vào khu vực quản trị.',
              status: 403,
            );
          }
          rethrow;
        }
      }
      if (generation != _generation) return;
      profile = synced;
      phase = SessionPhase.ready;
      notifyListeners();
    } catch (failure) {
      if (generation != _generation) return;
      _fail(failure);
    }
  }

  void _fail(Object failure) {
    error = ClientFailure.messageFor(failure);
    phase = SessionPhase.failed;
    notifyListeners();
  }

  void updateProfile(Map<String, dynamic> value) {
    if (phase != SessionPhase.ready || value['id'] != profile?['id']) return;
    profile = value;
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    await api.auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()
      ..setCustomParameters({'prompt': 'select_account'});
    await api.auth.signInWithPopup(provider);
  }

  Future<void> register(String email, String password) async {
    final account = await api.auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    await account.user?.sendEmailVerification();
  }

  Future<void> resetPassword(String email) =>
      api.auth.sendPasswordResetEmail(email: email);

  Future<void> resendVerification() async {
    await api.auth.currentUser?.sendEmailVerification();
  }

  Future<void> refreshVerification() async {
    await api.auth.currentUser?.reload();
    await api.auth.currentUser?.getIdToken(true);
    final updated = await api.syncAccount();
    updateProfile(updated);
  }

  Future<void> signOut() => api.auth.signOut();

  @override
  void dispose() {
    ++_generation;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
