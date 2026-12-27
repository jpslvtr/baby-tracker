import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/family_store.dart';
import '../services/stats.dart';
import '../services/tracked.dart';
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

    Widget withSleeps(Widget Function(List<Entry>? sleeps) build) =>
        settings.sleep.isAddable
        ? _Latest(ready: widget.ready, tracked: Tracked.sleep, builder: build)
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
                if (kinds.isEmpty && !settings.vitaminD.isAddable)
                  const Section(
                    child: Text(
                      'Nothing is turned on. Choose what to track in Settings.',
                    ),
                  ),
                if (kinds.isNotEmpty)
                  Section(
                    title: 'New Entry',
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                        if (kind == null ||
                            kind == EntryKind.sleep && ongoing != null)
                          const SizedBox(height: 12),
                        if (kind == null)
                          AppButton(
                            'Add Entry',
                            tone: ButtonTone.primary,
                            onPressed: () => _showStatus(
                              const StatusBox.error(
                                'Select an entry type first',
                              ),
                            ),
                          )
                        else if (kind == EntryKind.sleep &&
                            ongoing != null) ...[
                          AppButton(
                            'End Sleep Now',
                            tone: ButtonTone.primary,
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
                              saveInBackground(
                                context,
                                store.save(family, entry),
                              );
                              _kind = null;
                              _showStatus(
                                const StatusBox.success(
                                  'Entry added successfully!',
                                ),
                              );
                            },
                          ),
                        ?_status,
                      ],
                    ),
                  ),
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

    final tiles = [
      if (settings.sleep.isAddable) ...[
        _TimerTile(
          label: ongoing == null ? 'Time Awake' : 'Time Asleep',
          value: (now) => sleeps == null
              ? 'Loading...'
              : _since(ongoing?.start ?? wokeAt, now, 'sleep'),
        ),
        _TimerTile(
          label: 'Sleep Time (${hourLabel(settings.dayStartHour)}+)',
          value: (now) => sleeps == null
              ? 'Loading...'
              : elapsed(napTime(sleeps!, now, ready.clock, settings)),
        ),
      ],
      if (settings.diapers.isAddable) ...[
        _single(Tracked.pee, 'Last Pee', 'pee'),
        _single(Tracked.poo, 'Last Poo', 'poo'),
      ],
      if (settings.anyBottleAddable)
        _single(
          Tracked.bottle,
          'Last Bottle',
          'bottles',
          intervalHours: settings.nextFeedHours,
        ),
      if (settings.solids.isAddable)
        _single(Tracked.solids, 'Last Solids Session', 'solids'),
      if (settings.pumping.isAddable)
        _single(
          Tracked.pump,
          'Last Pump',
          'pumps',
          intervalHours: settings.nextPumpHours,
        ),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    // The border color shows through the gaps as lines between the tiles.
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.border,
        borderRadius: cardCorners,
      ),
      child: Column(
        spacing: 1,
        children: [
          for (var i = 0; i < tiles.length; i += 2)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 1,
                children: [
                  for (final tile in tiles.skip(i).take(2))
                    Expanded(child: tile),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _since(DateTime? time, DateTime now, String what) =>
      time == null ? 'No $what recorded' : elapsed(now.difference(time));

  Widget _single(
    Tracked tracked,
    String label,
    String what, {
    double? intervalHours,
  }) => _Latest(
    ready: ready,
    tracked: tracked,
    builder: (entries) {
      final last = entries == null ? null : tracked.latestIn(entries);
      return _TimerTile(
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
      );
    },
  );
}

/// Builds with the entries for [tracked], newest first, or null while they
/// load. Looks past the recent days only when they have none.
class _Latest extends StatelessWidget {
  const _Latest({
    required this.ready,
    required this.tracked,
    required this.builder,
  });

  final Ready ready;
  final Tracked tracked;
  final Widget Function(List<Entry>? entries) builder;

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :clock) = ready;
    final store = context.read<AppState>().store;
    final (:type, :count) = tracked.source!;
    return LiveQuery<List<Entry>>(
      query: (family.id, clock.recentDays),
      watch: () => store.watchRecent(family, clock),
      builder: (_, recent) {
        final found = recent?.where(tracked.matches).toList();
        if (found == null || found.isNotEmpty) return builder(found);
        return LiveQuery<List<Entry>>(
          query: (family.id, type, count),
          watch: () => store.watchLatest(family, type, count),
          builder: (_, older) =>
              builder(older?.where(tracked.matches).toList()),
        );
      },
    );
  }
}

class _TimerTile extends StatelessWidget {
  const _TimerTile({required this.label, required this.value, this.detail});

  final String label;
  final String Function(DateTime now) value;
  final String Function(DateTime now)? detail;

  @override
  Widget build(BuildContext context) => Container(
    color: context.colors.card,
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
    child: EverySecond(
      builder: (_, now) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MicroLabel(label),
          const SizedBox(height: 2),
          Text(
            value(now),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (detail != null)
            Text(
              detail!(now),
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: context.colors.mutedText,
                fontFeatures: [FontFeature.tabularFigures()],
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
        return Section(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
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
