import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../app_state.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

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
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: AbsorbPointer(
            absorbing: _busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.child_care, size: 72, color: accent),
                const SizedBox(height: 12),
                Text(
                  'Baby Tracker',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Diapers, bottles and sleep, shared by family.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedText),
                ),
                const SizedBox(height: 40),
                SignInWithAppleButton(
                  style: SignInWithAppleButtonStyle.white,
                  height: 48,
                  onPressed: () => _run((auth) => auth.signInWithApple()),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () => _run((auth) => auth.signInWithGoogle()),
                  child: const Text(
                    'Sign in with Google',
                    style: TextStyle(fontSize: 19),
                  ),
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
    TextField(
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      autocorrect: false,
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(labelText: 'Email'),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _password,
      obscureText: true,
      autofillHints: [
        _creating ? AutofillHints.newPassword : AutofillHints.password,
      ],
      decoration: const InputDecoration(labelText: 'Password'),
    ),
    const SizedBox(height: 12),
    FilledButton(
      onPressed: () => _run(
        (auth) => _creating
            ? auth.createAccount(_email.text, _password.text)
            : auth.signInWithPassword(_email.text, _password.text),
      ),
      child: Text(_creating ? 'Create account' : 'Sign in'),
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
