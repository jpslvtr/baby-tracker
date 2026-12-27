import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/family_clock.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/zone_sheet.dart';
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

  /// The other tabs load as soon as the first is on screen, so that they are
  /// ready when opened.
  bool _loadsAll = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => setState(() => _loadsAll = true),
    );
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
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.colors.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (tab) => setState(() => _tab = tab),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.add_circle_outline),
                selectedIcon: Icon(Icons.add_circle),
                label: 'Add Entry',
              ),
              NavigationDestination(
                icon: Icon(Icons.view_list_outlined),
                selectedIcon: Icon(Icons.view_list),
                label: 'Data',
              ),
              NavigationDestination(
                icon: Icon(Icons.show_chart),
                label: 'Graphs',
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: _Header(ready: ready),
            ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                sizing: StackFit.expand,
                children: [
                  AddTab(ready: ready),
                  if (_loadsAll) ...[
                    DataTab(key: ValueKey(('data', today)), ready: ready),
                    GraphsTab(key: ValueKey(('graphs', today)), ready: ready),
                  ],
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
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          ready.settings.title,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
        ),
      ),
      _ZoneButton(familyZone: ready.settings.timeZone),
      const SizedBox(width: 8),
      SizedBox.square(
        dimension: 38,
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

/// Changes the time zone this phone shows, without changing the family's.
class _ZoneButton extends StatelessWidget {
  const _ZoneButton({required this.familyZone});

  final String familyZone;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final shown = state.displayZone ?? familyZone;
    return Tooltip(
      message: 'Time zone',
      child: SizedBox(
        width: 66,
        height: 38,
        child: AppButton(
          zoneAbbreviation(shown),
          fontSize: 13,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          onPressed: () async {
            final zone = await pickZone(context, selected: shown);
            if (zone != null) {
              state.setDisplayZone(zone == familyZone ? null : zone);
            }
          },
        ),
      ),
    );
  }
}
