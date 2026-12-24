import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'family_store.dart';

enum SignInMethod { apple, google, password }

/// The person closed the sign-in sheet, so there is nothing to report.
class SignInCancelled implements Exception {
  const SignInCancelled();
}

class AuthService {
  AuthService(this._auth);

  final FirebaseAuth _auth;
  Future<void>? _googleReady;

  Stream<User?> get userChanges => _auth.authStateChanges();

  Future<void> signInWithApple() async =>
      _guard(() async => _auth.signInWithCredential((await _apple()).$1));

  Future<void> signInWithGoogle() async =>
      _guard(() async => _auth.signInWithCredential(await _google()));

  Future<void> signInWithPassword(String email, String password) => _guard(
    () => _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ),
  );

  Future<void> createAccount(String email, String password) => _guard(
    () => _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ),
  );

  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  Future<void> signOut() async {
    await _auth.signOut();
    if (_googleReady != null) await GoogleSignIn.instance.signOut();
  }

  SignInMethod methodOf(User user) {
    final providers = user.providerData.map((info) => info.providerId);
    if (providers.contains('apple.com')) return SignInMethod.apple;
    if (providers.contains('google.com')) return SignInMethod.google;
    return SignInMethod.password;
  }

  /// Confirms who is asking, runs [deleteData], then deletes the account.
  /// Firebase refuses to delete an account without a recent sign-in, so that
  /// happens first: otherwise the data could go while the account stays.
  Future<void> deleteAccount(
    User user, {
    String? password,
    required Future<void> Function() deleteData,
  }) async {
    await _guard(() async {
      String? appleCode;
      switch (methodOf(user)) {
        case SignInMethod.apple:
          final (credential, code) = await _apple();
          appleCode = code;
          await user.reauthenticateWithCredential(credential);
        case SignInMethod.google:
          await user.reauthenticateWithCredential(await _google());
        case SignInMethod.password:
          await user.reauthenticateWithCredential(
            EmailAuthProvider.credential(
              email: user.email!,
              password: password ?? '',
            ),
          );
      }
      await deleteData();
      if (appleCode != null) {
        await _auth.revokeTokenWithAuthorizationCode(appleCode);
      }
      await user.delete();
    });
  }

  Future<(AuthCredential, String)> _apple() async {
    const characters =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
    final random = Random.secure();
    final nonce = [
      for (var i = 0; i < 32; i++)
        characters[random.nextInt(characters.length)],
    ].join();
    final apple = await SignInWithApple.getAppleIDCredential(
      scopes: [AppleIDAuthorizationScopes.email],
      nonce: sha256.convert(utf8.encode(nonce)).toString(),
    );
    final credential = OAuthProvider('apple.com').credential(
      idToken: apple.identityToken,
      rawNonce: nonce,
      accessToken: apple.authorizationCode,
    );
    return (credential, apple.authorizationCode);
  }

  Future<AuthCredential> _google() async {
    await (_googleReady ??= GoogleSignIn.instance.initialize());
    final account = await GoogleSignIn.instance.authenticate();
    return GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) {
        throw const SignInCancelled();
      }
      throw const UserFacingError('Apple sign-in failed. Please try again.');
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const SignInCancelled();
      }
      throw const UserFacingError('Google sign-in failed. Please try again.');
    } on FirebaseAuthException catch (error) {
      throw UserFacingError(switch (error.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => 'That email and password do not match an account.',
        'invalid-email' => 'Enter a valid email address.',
        'email-already-in-use' => 'That email already has an account.',
        'weak-password' => 'Use a password with at least 6 characters.',
        'user-mismatch' => 'Sign in with the same account you are deleting.',
        'account-exists-with-different-credential' =>
          'That email already uses a different way to sign in.',
        'network-request-failed' => 'You appear to be offline.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        _ => 'Something went wrong (${error.code}). Please try again.',
      });
    }
  }
}
