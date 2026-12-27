import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_10y.dart' as zones;

import 'app_state.dart';
import 'screens/family_setup_page.dart';
import 'screens/home_page.dart';
import 'screens/login_page.dart';
import 'services/auth_service.dart';
import 'services/emulator_sign_in.dart';
import 'services/family_store.dart';
import 'services/home_widgets.dart';
import 'theme.dart';
import 'widgets/controls.dart';

/// Set with --dart-define=EMULATOR=true to test without touching real data.
const _useEmulator = bool.fromEnvironment('EMULATOR');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  zones.initializeTimeZones();
  await Firebase.initializeApp();
  if (_useEmulator) {
    await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
    FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8088);
  }
  // Lets Firestore index the entries stored on the phone, so that a query does
  // not have to scan them all.
  FirebaseFirestore.instance
      .persistentCacheIndexManager()
      ?.enableIndexAutoCreation();
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(
    AuthService(
      FirebaseAuth.instance,
      google: _useEmulator ? emulatorGoogleCredential : null,
    ),
    FamilyStore(FirebaseFirestore.instance),
    prefs,
  );
  HomeWidgets(state, usesEmulator: _useEmulator);
  runApp(
    ChangeNotifierProvider(create: (_) => state, child: const BurpLogApp()),
  );
}

class BurpLogApp extends StatelessWidget {
  const BurpLogApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Burp Log',
    theme: lightTheme,
    darkTheme: darkTheme,
    themeMode: context.select((AppState state) => state.themeMode),
    themeAnimationStyle: AnimationStyle.noAnimation,
    // Not every screen has an app bar to choose the status bar's color.
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: child!,
    ),
    debugShowCheckedModeBanner: false,
    home: const AuthWrapper(),
  );
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) =>
      switch (context.watch<AppState>().stage) {
        Loading() => const Scaffold(
          body: Center(child: CircularProgressIndicator.adaptive()),
        ),
        LoadFailed() => const _LoadFailedPage(),
        SignedOut() => const LoginPage(),
        NeedsFamily(:final user) => FamilySetupPage(user: user),
        NeedsSettings(:final user, :final family) => FamilySetupPage(
          user: user,
          family: family,
        ),
        final Ready ready => HomePage(ready: ready),
      };
}

class _LoadFailedPage extends StatelessWidget {
  const _LoadFailedPage();

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load your family. Check your connection.'),
            const SizedBox(height: 16),
            SizedBox(
              width: 200,
              child: AppButton('Try again', onPressed: state.retry),
            ),
            TextButton(
              onPressed: state.auth.signOut,
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
