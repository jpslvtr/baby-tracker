import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../widgets/controls.dart';
import 'entries_view.dart';
import 'week_view.dart';

enum _View { entries, week }

class DataTab extends StatefulWidget {
  const DataTab({super.key, required this.ready});

  final Ready ready;

  @override
  State<DataTab> createState() => _DataTabState();
}

class _DataTabState extends State<DataTab> {
  _View _view = _View.entries;

  @override
  Widget build(BuildContext context) {
    final ready = widget.ready;
    final weekStart = context.select((AppState state) => state.weekStart);
    final firstWeek = ready.settings.birthDate.weekStart(weekStart);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Segmented<_View>(
            value: _view,
            options: const {_View.entries: 'Entries', _View.week: 'Week'},
            onChanged: (view) => setState(() => _view = view),
          ),
        ),
        Expanded(
          // Both stay loaded, so that switching does not wait.
          child: IndexedStack(
            index: _view.index,
            sizing: StackFit.expand,
            children: [
              EntriesView(ready: ready),
              WeekView(
                key: ValueKey(firstWeek),
                ready: ready,
                weekStart: weekStart,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
