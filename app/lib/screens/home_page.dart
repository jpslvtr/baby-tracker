import 'package:flutter/material.dart';

import '../app_state.dart';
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

  @override
  Widget build(BuildContext context) {
    final ready = widget.ready;
    final name = ready.settings.babyName;
    return Scaffold(
      appBar: AppBar(
        title: Text(name.isEmpty ? 'Baby Tracker' : name),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      // Only the open tab listens for changes.
      body: SafeArea(
        child: switch (_tab) {
          0 => AddTab(ready: ready),
          1 => DataTab(ready: ready),
          _ => GraphsTab(ready: ready),
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (tab) => setState(() => _tab = tab),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            label: 'Add',
          ),
          NavigationDestination(icon: Icon(Icons.list), label: 'Data'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Graphs'),
        ],
      ),
    );
  }
}
