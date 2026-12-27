import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';

/// Who the Google button signs in as on the Firebase emulator, which accepts
/// made-up accounts.
String emulatorEmail = 'owner@example.com';

Future<AuthCredential> emulatorGoogleCredential() async =>
    GoogleAuthProvider.credential(
      idToken: jsonEncode({
        'sub': emulatorEmail,
        'email': emulatorEmail,
        'email_verified': true,
      }),
    );
