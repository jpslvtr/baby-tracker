import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../app_state.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(AuthService auth) signIn) async {
    setState(() => _busy = true);
    final auth = context.read<AppState>().auth;
    await attempt(context, () => signIn(auth));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      body: AbsorbPointer(
        absorbing: _busy,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SafeArea(
              minimum: const EdgeInsets.all(20),
              // Scrolls when large text does not fit a small phone.
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(),
                        const Text(
                          'Burp\nLog',
                          style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -1.5,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          "Track your baby's day.",
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.mutedText,
                          ),
                        ),
                        const Spacer(),
                        AppButton(
                          'Continue with Google',
                          leading: Image.asset(
                            'assets/google_logo.png',
                            height: 18,
                          ),
                          tone: ButtonTone.outlined,
                          fontSize: 18,
                          height: 48,
                          onPressed: () =>
                              _run((auth) => auth.signInWithGoogle()),
                        ),
                        const SizedBox(height: 12),
                        AppButton(
                          'Continue with Apple',
                          leading: CustomPaint(
                            size: const Size(16, 20),
                            painter: AppleLogoPainter(color: colors.card),
                          ),
                          tone: ButtonTone.primary,
                          fontSize: 18,
                          height: 48,
                          onPressed: () =>
                              _run((auth) => auth.signInWithApple()),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_busy)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: colors.cardBox,
                child: const CircularProgressIndicator.adaptive(),
              ),
          ],
        ),
      ),
    );
  }
}
