import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/family_store.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/entry_form.dart';
import '../widgets/tab_panel.dart';

/// Saves without waiting for the server, which never answers while offline.
void saveInBackground(BuildContext context, Future<void> write) {
  final messenger = ScaffoldMessenger.of(context);
  write.catchError((Object error) {
    debugPrint('Write failed: $error');
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Could not save that change. Please try again.'),
      ),
    );
  });
}

class AddTab extends StatefulWidget {
  const AddTab({super.key, required this.ready});

  final Ready ready;

  @override
  State<AddTab> createState() => _AddTabState();
}

class _AddTabState extends State<AddTab> {
  EntryKind? _kind;
  Widget? _status;
  Timer? _statusTimer;

  void _showStatus(Widget status) {
    _statusTimer?.cancel();
    setState(() => _status = status);
    _statusTimer = Timer(
      const Duration(seconds: 3),
      () => setState(() => _status = null),
    );
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :settings, :clock) = widget.ready;
    final store = context.read<AppState>().store;
    final kinds = EntryKind.addable(settings);
    final kind = kinds.contains(_kind) ? _kind : null;

    // Long enough to include a sleep that began before today.
    Widget withSleeps(Widget Function(List<Entry>? sleeps) build) =>
        settings.sleep.isAddable
        ? LiveQuery<List<Entry>>(
            query: (family.id, 'Sleep'),
            watch: () => store.watchLatest(family, 'Sleep', 20),
            builder: (_, sleeps) => build(sleeps),
          )
        : build(const []);

    return withSleeps((sleeps) {
      final latest = sleeps?.firstOrNull;
      final ongoing = latest is SleepEntry && latest.end == null
          ? latest
          : null;
      return TabPanel(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Timers(ready: widget.ready, sleeps: sleeps, ongoing: ongoing),
                if (settings.vitaminD.isAddable)
                  _VitaminD(ready: widget.ready, store: store),
                LabeledField(
                  'Entry Type',
                  child: Select<EntryKind?>(
                    value: kind,
                    options: {
                      null: 'Select type...',
                      for (final option in kinds) option: option.label,
                    },
                    onChanged: (picked) => setState(() {
                      _kind = picked;
                      _status = null;
                    }),
                  ),
                ),
                if (kind == null)
                  BevelButton(
                    'Add Entry',
                    onPressed: () => _showStatus(
                      const StatusBox.error('Select an entry type first'),
                    ),
                  )
                else if (kind == EntryKind.sleep && ongoing != null) ...[
                  BevelButton(
                    'End Sleep Now',
                    onPressed: () => saveInBackground(
                      context,
                      store.save(
                        family,
                        SleepEntry(
                          id: ongoing.id,
                          start: ongoing.start,
                          notes: ongoing.notes,
                          end: DateTime.now(),
                        ),
                      ),
                    ),
                  ),
                  StatusBox.error(
                    'Sleep entry ongoing since '
                    '${clock.dateTime(ongoing.start)}. '
                    'End that entry before adding a new one.',
                  ),
                ] else
                  EntryForm(
                    key: ValueKey(kind),
                    ready: widget.ready,
                    kind: kind,
                    onSubmit: (entry) {
                      saveInBackground(context, store.save(family, entry));
                      _kind = null;
                      _showStatus(
                        const StatusBox.success('Entry added successfully!'),
                      );
                    },
                  ),
                ?_status,
              ],
            ),
          ),
        ],
      );
    });
  }
}

class _Timers extends StatelessWidget {
  const _Timers({
    required this.ready,
    required this.sleeps,
    required this.ongoing,
  });

  final Ready ready;
  final List<Entry>? sleeps;
  final SleepEntry? ongoing;

  @override
  Widget build(BuildContext context) {
    final settings = ready.settings;
    final latest = sleeps?.firstOrNull;
    final wokeAt = latest is SleepEntry ? latest.end : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 8) / 2;
        Widget tile(String label, String Function(DateTime now) value) =>
            SizedBox(
              width: width,
              child: _TimerTile(label: label, value: value),
            );

        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (settings.sleep.isAddable) ...[
              tile(
                ongoing == null ? 'Time Awake' : 'Time Asleep',
                (now) => sleeps == null
                    ? 'Loading...'
                    : _since(ongoing?.start ?? wokeAt, now, 'sleep'),
              ),
              tile(
                'Sleep Time (${hourLabel(settings.dayStartHour)}+)',
                (now) => sleeps == null
                    ? 'Loading...'
                    : elapsed(napTime(sleeps!, now, ready.clock, settings)),
              ),
            ],
            _LatestTile(
              ready: ready,
              type: 'Diaper',
              count: 30,
              tile: (entries) {
                DateTime? last(bool Function(DiaperKind) matches) => entries
                    ?.whereType<DiaperEntry>()
                    .where((entry) => matches(entry.kind))
                    .firstOrNull
                    ?.start;
                final pee = last((kind) => kind.hasPee);
                final poo = last((kind) => kind.hasPoo);
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    tile(
                      'Last Pee',
                      (now) => entries == null
                          ? 'Loading...'
                          : _since(pee, now, 'pee'),
                    ),
                    tile(
                      'Last Poo',
                      (now) => entries == null
                          ? 'Loading...'
                          : _since(poo, now, 'poo'),
                    ),
                  ],
                );
              },
            ),
            if (settings.anyBottleAddable)
              _single(
                'Feed',
                'Last Bottle',
                'bottles',
                width,
                settings.nextFeedHours,
              ),
            if (settings.solids.isAddable)
              _single('Solids', 'Last Solids Session', 'solids', width, null),
            if (settings.pumping.isAddable)
              _single(
                'Pump',
                'Last Pump',
                'pumps',
                width,
                settings.nextPumpHours,
              ),
          ],
        );
      },
    );
  }

  static String _since(DateTime? time, DateTime now, String what) =>
      time == null ? 'No $what recorded' : elapsed(now.difference(time));

  Widget _single(
    String type,
    String label,
    String what,
    double width,
    double? intervalHours,
  ) => _LatestTile(
    ready: ready,
    type: type,
    count: 1,
    tile: (entries) {
      final last = entries?.firstOrNull?.start;
      return SizedBox(
        width: width,
        child: _TimerTile(
          label: label,
          value: (now) =>
              entries == null ? 'Loading...' : _since(last, now, what),
          detail: last == null || intervalHours == null
              ? null
              : (now) => [
                  'Next $what:',
                  ...projectedTimes(
                    last,
                    intervalHours,
                    now,
                  ).map(ready.clock.time),
                ].join('\n'),
        ),
      );
    },
  );
}

class _LatestTile extends StatelessWidget {
  const _LatestTile({
    required this.ready,
    required this.type,
    required this.count,
    required this.tile,
  });

  final Ready ready;
  final String type;
  final int count;
  final Widget Function(List<Entry>? entries) tile;

  @override
  Widget build(BuildContext context) => LiveQuery<List<Entry>>(
    query: (ready.family.id, type),
    watch: () =>
        context.read<AppState>().store.watchLatest(ready.family, type, count),
    builder: (_, entries) => tile(entries),
  );
}

class _TimerTile extends StatelessWidget {
  const _TimerTile({required this.label, required this.value, this.detail});

  final String label;
  final String Function(DateTime now) value;
  final String Function(DateTime now)? detail;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(8),
    decoration: cardDecoration(),
    child: EverySecond(
      builder: (_, now) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: mutedText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value(now),
            style: const TextStyle(
              fontFamily: monospaceFont,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: accentLight,
            ),
          ),
          if (detail != null)
            Text(
              detail!(now),
              style: const TextStyle(
                fontFamily: monospaceFont,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: mutedText,
              ),
            ),
        ],
      ),
    ),
  );
}

class _VitaminD extends StatelessWidget {
  const _VitaminD({required this.ready, required this.store});

  final Ready ready;
  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final CalendarDay today = ready.clock.today;
    return LiveQuery<Set<CalendarDay>>(
      query: (ready.family.id, today),
      watch: () => store.watchVitaminD(ready.family, today, today),
      builder: (context, given) {
        final isGiven = given?.contains(today) ?? false;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
          decoration: cardDecoration(),
          child: CheckRow(
            isGiven ? 'Vitamin D drop given' : 'Record Vitamin D drop',
            value: isGiven,
            onChanged: given == null
                ? null
                : (value) => saveInBackground(
                    context,
                    store.setVitaminD(ready.family, today, value),
                  ),
          ),
        );
      },
    );
  }
}
