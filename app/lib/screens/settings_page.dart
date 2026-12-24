import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/settings_form.dart';
import 'account_actions.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _invite(BuildContext context, Ready ready) async {
    String? code;
    final worked = await attempt(
      context,
      () async => code = await context.read<AppState>().store.createInvite(
        ready.user,
        ready.family,
      ),
      failure: 'Could not create a code. Check your connection.',
    );
    if (!worked || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invite code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              code!,
              style: const TextStyle(fontSize: 28, letterSpacing: 4),
            ),
            const SizedBox(height: 12),
            const Text(
              'Anyone with this code can see and change your family\'s '
              'entries. It works for 7 days.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code!));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Copy and close'),
          ),
        ],
      ),
    );
  }

  Future<void> _leave(BuildContext context, Ready ready) async {
    final state = context.read<AppState>();
    final agreed = await confirm(
      context,
      title: 'Leave this family?',
      message:
          'You will need a new invite code to come back. If nobody else is '
          'in this family, its entries are deleted for good.',
      action: 'Leave',
    );
    if (!agreed || !context.mounted) return;
    await attempt(
      context,
      () => state.leaveFamily(ready.user, ready.family),
      failure: 'Could not leave. Check your connection and try again.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final stage = state.stage;
    if (stage is! Ready) {
      // Signed out, deleted, or lost access while this page was open.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      });
      return const Scaffold();
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stage.family.canInvite)
                FilledButton.tonalIcon(
                  onPressed: () => _invite(context, stage),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Invite a family member'),
                ),
              PickerField(
                label: 'Show times on this phone in',
                value: state.displayZone ?? 'Family time zone',
                onTap: () async {
                  final zone = await pickZone(context);
                  if (zone != null) await state.setDisplayZone(zone);
                },
                onClear: state.displayZone == null
                    ? null
                    : () => state.setDisplayZone(null),
              ),
              const Divider(height: 32),
              SettingsForm(
                initial: stage.settings,
                saveLabel: 'Save changes',
                onSave: (settings) async {
                  await state.store.saveSettings(stage.family, settings);
                  if (context.mounted) showMessage(context, 'Saved');
                },
              ),
              const Divider(height: 32),
              Text(
                'Signed in as ${stage.user.email ?? 'a private account'}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: mutedText),
              ),
              TextButton(
                onPressed: state.auth.signOut,
                child: const Text('Sign out'),
              ),
              if (stage.family.canInvite)
                TextButton(
                  onPressed: () => _leave(context, stage),
                  child: const Text('Leave this family'),
                ),
              TextButton(
                onPressed: () =>
                    deleteAccount(context, stage.user, stage.family),
                child: Text(
                  'Delete account',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              const PageLink.support(),
              const PageLink.privacy(),
              TextButton(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'Baby Tracker',
                ),
                child: const Text('Licenses'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
