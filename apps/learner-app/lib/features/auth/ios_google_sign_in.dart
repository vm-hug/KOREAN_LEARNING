import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:platform_client/platform_client.dart';

const _googleSignIn = MethodChannel('hoc_han/google_sign_in');

Future<AuthCredential?> signInToGoogleOnIos() async {
  try {
    final idToken = await _googleSignIn.invokeMethod<String>('signIn');
    return idToken == null
        ? null
        : GoogleAuthProvider.credential(idToken: idToken);
  } on PlatformException catch (error) {
    throw ClientFailure(error.message ?? 'Chưa đăng nhập được bằng Google.');
  }
}
