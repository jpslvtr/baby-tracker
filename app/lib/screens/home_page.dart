import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/family_clock.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/settings_form.dart';
import 'add_tab.dart';
import 'data_tab.dart';
import 'graphs_tab.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.ready});

  final Ready ready;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  /// Tabs stay as they were left, but do not load until first opened.
  final _opened = {0};
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The day may have changed while the app was away.
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.ready;
    // Their dates default to today, so they start over on a new day.
    final today = ready.clock.today;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: _Header(ready: ready),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                spacing: 6,
                children: [
                  for (final (tab, label) in [
                    'Add Entry',
                    'Data',
                    'Graphs',
                  ].indexed)
                    Expanded(
                      child: AppButton(
                        label,
                        tone: tab == _tab
                            ? ButtonTone.selected
                            : ButtonTone.plain,
                        fontSize: 15,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onPressed: () => setState(() {
                          _tab = tab;
                          _opened.add(tab);
                        }),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                sizing: StackFit.expand,
                children: [
                  AddTab(ready: ready),
                  if (_opened.contains(1))
                    DataTab(key: ValueKey(('data', today)), ready: ready)
                  else
                    const SizedBox.shrink(),
                  if (_opened.contains(2))
                    GraphsTab(key: ValueKey(('graphs', today)), ready: ready)
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.ready});

  final Ready ready;

  @override
  Widget build(BuildContext context) {
    final name = ready.settings.babyName;
    return Row(
      children: [
        Expanded(
          child: Text(
            name.isEmpty ? 'Baby Tracker' : name,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
            ),
          ),
        ),
        _ZoneMenu(familyZone: ready.settings.timeZone),
        const SizedBox(width: 8),
        SizedBox.square(
          dimension: 40,
          child: AppButton.icon(
            'Settings',
            icon: Icons.settings,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ),
      ],
    );
  }
}

/// Changes the time zone this phone shows, without changing the family's.
class _ZoneMenu extends StatelessWidget {
  const _ZoneMenu({required this.familyZone});

  final String familyZone;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final shown = state.displayZone ?? familyZone;
    return PopupMenuButton<Future<void> Function()>(
      tooltip: 'Time zone',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        for (final zone in {familyZone, ?state.otherZone})
          CheckedPopupMenuItem(
            checked: zone == shown,
            value: () => state.setDisplayZone(zone == familyZone ? null : zone),
            child: Text(zoneLabel(zone)),
          ),
        PopupMenuItem(
          value: () async {
            final zone = await pickZone(context);
            if (zone != null) {
              await state.setDisplayZone(zone == familyZone ? null : zone);
            }
          },
          child: const Text('Other time zone...'),
        ),
      ],
      child: Container(
        height: 40,
        constraints: const BoxConstraints(minWidth: 66),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: boxDecoration,
        child: Text(
          zoneAbbreviation(shown),
          style: const TextStyle(fontSize: 14, color: mutedText),
        ),
      ),
    );
  }
}
