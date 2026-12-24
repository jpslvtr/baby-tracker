import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/auth_service.dart';
import '../services/family_store.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';

/// Asks first, then deletes the account and any data only this person has.
Future<void> deleteAccount(
  BuildContext context,
  User user,
  Family? family,
) async {
  final state = context.read<AppState>();
  final agreed = await confirm(
    context,
    title: 'Delete account?',
    message: family != null && !family.canInvite
        ? 'This deletes your sign-in. Your family\'s entries stay on the '
              'website. This cannot be undone.'
        : 'This deletes your sign-in. If nobody else is in your family, it '
              'also deletes every entry. This cannot be undone.',
    action: 'Delete',
  );
  if (!agreed || !context.mounted) return;

  String? password;
  if (state.auth.methodOf(user) == SignInMethod.password) {
    password = await _askPassword(context);
    if (password == null || !context.mounted) return;
  }
  await attempt(
    context,
    () => state.deleteAccount(user, family, password: password),
    failure: 'Could not delete the account. Please try again.',
  );
}

Future<String?> _askPassword(BuildContext context) {
  var password = '';
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Confirm your password'),
      content: LabeledField(
        'Password',
        child: TextField(
          autofocus: true,
          obscureText: true,
          onChanged: (value) => password = value,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, password),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
}

class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key, required this.user, this.family});

  final User user;
  final Family? family;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: 'Account',
    icon: const Icon(Icons.person),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: context.read<AppState>().auth.signOut,
        child: const Text('Sign out'),
      ),
      PopupMenuItem(
        value: () => deleteAccount(context, user, family),
        child: const Text('Delete account'),
      ),
    ],
  );
}
