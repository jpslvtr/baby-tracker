import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../app_state.dart';
import '../theme.dart';
import '../services/auth_service.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showEmail = false;
  bool _creating = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<bool> _run(Future<void> Function(AuthService auth) action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final auth = context.read<AppState>().auth;
    final worked = await attempt(context, () => action(auth));
    if (mounted) setState(() => _busy = false);
    return worked;
  }

  Future<void> _resetPassword() async {
    if (await _run((auth) => auth.sendPasswordReset(_email.text)) && mounted) {
      showMessage(
        context,
        'If that email has an account, a reset link is on its way.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.fromLTRB(28, 38, 28, 10),
          decoration: context.colors.box,
          child: AbsorbPointer(
            absorbing: _busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Baby Tracker',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 15),
                AppButton(
                  'Continue with Google',
                  leading: Image.asset('assets/google_logo.png', height: 20),
                  tone: ButtonTone.primary,
                  onPressed: () => _run((auth) => auth.signInWithGoogle()),
                ),
                const SizedBox(height: 12),
                SignInWithAppleButton(
                  text: 'Continue with Apple',
                  style: Theme.of(context).brightness == Brightness.dark
                      ? SignInWithAppleButtonStyle.white
                      : SignInWithAppleButtonStyle.black,
                  height: 48,
                  borderRadius: corners,
                  onPressed: () => _run((auth) => auth.signInWithApple()),
                ),
                const SizedBox(height: 12),
                if (_showEmail)
                  ..._emailForm()
                else
                  TextButton(
                    onPressed: () => setState(() => _showEmail = true),
                    child: const Text('Use email instead'),
                  ),
                const PageLink.privacy(),
                SizedBox(
                  height: 32,
                  child: _busy
                      ? const Center(
                          child: CircularProgressIndicator.adaptive(),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _emailForm() => [
    LabeledField(
      'Email',
      child: TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
      ),
    ),
    LabeledField(
      'Password',
      child: TextField(
        controller: _password,
        obscureText: true,
        autofillHints: [
          _creating ? AutofillHints.newPassword : AutofillHints.password,
        ],
      ),
    ),
    const SizedBox(height: 4),
    AppButton(
      _creating ? 'Create account' : 'Sign in',
      onPressed: () => _run(
        (auth) => _creating
            ? auth.createAccount(_email.text, _password.text)
            : auth.signInWithPassword(_email.text, _password.text),
      ),
    ),
    TextButton(
      onPressed: () => setState(() => _creating = !_creating),
      child: Text(
        _creating ? 'I already have an account' : 'Create a new account',
      ),
    ),
    if (!_creating)
      TextButton(
        onPressed: _resetPassword,
        child: const Text('Reset password'),
      ),
  ];
}
