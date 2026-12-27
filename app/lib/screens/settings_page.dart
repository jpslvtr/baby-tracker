import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/family_settings.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/settings_form.dart';
import 'account_actions.dart';
import 'add_tab.dart';
import 'export_page.dart';
import 'licenses_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Stream<bool>? _isGuest;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    if (state.stage case Ready(:final user, :final family)
        when family.isWebsite) {
      _isGuest = state.store.watchIsGuest(user);
    }
  }

  Future<void> _invite(BuildContext context, Ready ready) {
    // Without a connection, saving the code would wait forever.
    final creating = context
        .read<AppState>()
        .store
        .createInvite(ready.user, ready.family)
        .timeout(const Duration(seconds: 10));
    return showDialog<void>(
      context: context,
      builder: (context) => FutureBuilder(
        future: creating,
        builder: (context, snapshot) {
          final code = snapshot.data;
          return AlertDialog(
            title: const Text('Invite code'),
            // The same size with or without the code, so that the window does
            // not jump when the code arrives.
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 40,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: switch (code) {
                        final code? => SelectableText(
                          code,
                          style: const TextStyle(
                            fontSize: 28,
                            letterSpacing: 4,
                          ),
                        ),
                        null when snapshot.hasError => const Text(
                          'Could not create a code.',
                        ),
                        null => const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  snapshot.hasError
                      ? 'Check your connection and try again.'
                      : 'Anyone with this code can see and change your '
                            'family\'s entries. It works once, within '
                            '7 days.',
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: snapshot.connectionState != ConnectionState.done
                    ? null
                    : () async {
                        if (code != null) {
                          await Clipboard.setData(ClipboardData(text: code));
                        }
                        if (context.mounted) Navigator.pop(context);
                      },
                child: Text(snapshot.hasError ? 'Close' : 'Copy and close'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _leave(BuildContext context, Ready ready) async {
    final state = context.read<AppState>();
    final agreed = await confirm(
      context,
      title: 'Leave this family?',
      message: ready.family.isWebsite
          ? 'You will need a new invite code to come back. The family keeps '
                'its entries.'
          : 'You will need a new invite code to come back. If nobody else is '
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
    return PopScope(
      // Leaving in the middle of typing still saves what was typed.
      onPopInvokedWithResult: (_, _) =>
          FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Section(
                  title: 'Appearance on This Phone',
                  padding: const EdgeInsets.all(12),
                  child: Segmented<ThemeMode>(
                    value: state.themeMode,
                    options: const {
                      ThemeMode.system: 'System',
                      ThemeMode.light: 'Light',
                      ThemeMode.dark: 'Dark',
                    },
                    onChanged: state.setThemeMode,
                  ),
                ),
                Section.rows(
                  title: 'Weeks',
                  note:
                      'On this phone, each week runs ${state.weekStart.label} '
                      'to ${state.weekStart.previous.label}.',
                  rows: [
                    SettingRow.choice<Weekday>(
                      context,
                      'Start On',
                      value: state.weekStart,
                      options: {
                        for (final day in Weekday.values) day: day.label,
                      },
                      onChanged: state.setWeekStart,
                    ),
                  ],
                ),
                SettingsForm.edit(
                  saved: stage.settings,
                  isBrandUsed: (brand) =>
                      state.store.isBrandUsed(stage.family, brand),
                  onChanged: (settings) => saveInBackground(
                    ScaffoldMessenger.of(context),
                    state.store.saveSettings(
                      stage.family,
                      settings,
                      saved: stage.settings,
                    ),
                  ),
                ),
                StreamBuilder<bool>(
                  stream: _isGuest,
                  builder: (context, isGuest) => Section.rows(
                    title: 'Account',
                    note:
                        'Signed in as ${stage.user.email ?? 'a private account'}',
                    rows: [
                      SettingRow(
                        'Invite a family member',
                        onTap: () => _invite(context, stage),
                      ),
                      SettingRow(
                        'Export entries',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ExportPage(ready: stage),
                          ),
                        ),
                      ),
                      SettingRow('Sign out', onTap: state.auth.signOut),
                      if (!stage.family.isWebsite || isGuest.data == true)
                        SettingRow(
                          'Leave this family',
                          onTap: () => _leave(context, stage),
                        ),
                      SettingRow(
                        'Delete account',
                        color: context.colors.error,
                        onTap: () =>
                            deleteAccount(context, stage.user, stage.family),
                      ),
                    ],
                  ),
                ),
                Section.rows(
                  title: 'About',
                  rows: [
                    SettingRow(
                      'Help',
                      onTap: () => openPage(context, 'support'),
                    ),
                    SettingRow(
                      'Privacy policy',
                      onTap: () => openPage(context, 'privacy'),
                    ),
                    SettingRow(
                      'Licenses',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const LicensesPage(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
