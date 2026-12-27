import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/family_store.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/settings_form.dart';
import 'account_actions.dart';

/// First run: join a family with a code, or start one.
class FamilySetupPage extends StatefulWidget {
  const FamilySetupPage({super.key, required this.user, this.family});

  final User user;

  /// Set when the family's data exists but its settings do not, as with the
  /// website's family the first time it opens the app.
  final Family? family;

  @override
  State<FamilySetupPage> createState() => _FamilySetupPageState();
}

class _FamilySetupPageState extends State<FamilySetupPage> {
  final _form = GlobalKey<SettingsFormState>();
  final _code = TextEditingController();
  bool _joining = false;

  @override
  void initState() {
    super.initState();
    _suggestZone();
  }

  Future<void> _suggestZone() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      _form.currentState?.suggestZone(zone.identifier);
    } catch (error) {
      debugPrint('Could not read the phone\'s time zone: $error');
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_joining) return;
    setState(() => _joining = true);
    final state = context.read<AppState>();
    await attempt(
      context,
      () async => state.open(
        widget.user,
        await state.store.joinFamily(widget.user, _code.text),
      ),
      failure: 'Could not join. Check your connection and try again.',
    );
    if (mounted) setState(() => _joining = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final family = widget.family;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up'),
        actions: [AccountMenu(user: widget.user, family: family)],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (family == null)
                Section(
                  title: 'Join your family',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'If someone sent you an invite code, enter it here.',
                      ),
                      LabeledField(
                        'Invite Code',
                        child: TextField(
                          controller: _code,
                          autocorrect: false,
                          scrollPadding: const EdgeInsets.fromLTRB(
                            20,
                            20,
                            20,
                            110,
                          ),
                          textCapitalization: TextCapitalization.characters,
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        _joining ? 'Joining...' : 'Join',
                        onPressed: _joining ? null : _join,
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Text(
                  family == null
                      ? 'Or start fresh:'
                      : 'Your past entries are here. '
                            'The app needs these settings once.',
                ),
              ),
              SettingsForm.setup(
                key: _form,
                hasHistory: family != null,
                onStart: (settings) async {
                  if (family == null) {
                    state.open(
                      widget.user,
                      await state.store.createFamily(widget.user, settings),
                    );
                  } else {
                    await state.store.saveSettings(family, settings);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
