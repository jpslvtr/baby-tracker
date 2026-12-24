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
import '../widgets/entry_form.dart';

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
      return ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _Timers(ready: widget.ready, sleeps: sleeps, ongoing: ongoing),
          if (settings.vitaminD.isAddable)
            _VitaminD(ready: widget.ready, store: store),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in kinds)
                ChoiceChip(
                  label: Text(option.label),
                  selected: option == kind,
                  onSelected: (selected) =>
                      setState(() => _kind = selected ? option : null),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (kind == EntryKind.sleep && ongoing != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('Asleep since ${clock.dateTime(ongoing.start)}'),
                    const SizedBox(height: 12),
                    FilledButton(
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
                      child: const Text('Awake now'),
                    ),
                  ],
                ),
              ),
            )
          else if (kind != null)
            EntryForm(
              key: ValueKey(kind),
              ready: widget.ready,
              kind: kind,
              onSubmit: (entry) {
                saveInBackground(context, store.save(family, entry));
                setState(() => _kind = null);
                showMessage(context, '${entry.title} added');
              },
            )
          else
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Choose what to add.',
                textAlign: TextAlign.center,
                style: TextStyle(color: mutedText),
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
                ongoing == null ? 'Time awake' : 'Time asleep',
                (now) => sleeps == null
                    ? '...'
                    : _since(ongoing?.start ?? wokeAt, now),
              ),
              tile(
                'Sleep since ${hourLabel(settings.dayStartHour)}',
                (now) => sleeps == null
                    ? '...'
                    : hoursAndMinutes(
                        napTime(sleeps!, now, ready.clock, settings),
                      ),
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
                      'Last pee',
                      (now) => entries == null ? '...' : _since(pee, now),
                    ),
                    tile(
                      'Last poo',
                      (now) => entries == null ? '...' : _since(poo, now),
                    ),
                  ],
                );
              },
            ),
            if (settings.anyBottleAddable)
              _single('Feed', 'Last bottle', width, settings.nextFeedHours),
            if (settings.solids.isAddable)
              _single('Solids', 'Last solids', width, null),
            if (settings.pumping.isAddable)
              _single('Pump', 'Last pump', width, settings.nextPumpHours),
          ],
        );
      },
    );
  }

  static String _since(DateTime? time, DateTime now) =>
      time == null ? 'None yet' : elapsed(now.difference(time));

  Widget _single(
    String type,
    String label,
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
          value: (now) => entries == null ? '...' : _since(last, now),
          detail: last == null || intervalHours == null
              ? null
              : (now) =>
                    'Next: ${projectedTimes(last, intervalHours, now).map(ready.clock.time).join(', ')}',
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
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: EverySecond(
        builder: (_, now) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: mutedText)),
            const SizedBox(height: 4),
            Text(
              value(now),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: accent,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            if (detail != null)
              Text(
                detail!(now),
                style: const TextStyle(fontSize: 12, color: mutedText),
              ),
          ],
        ),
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
      builder: (context, given) => CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Vitamin D today'),
        value: given?.contains(today) ?? false,
        onChanged: given == null
            ? null
            : (value) => saveInBackground(
                context,
                store.setVitaminD(ready.family, today, value ?? false),
              ),
      ),
    );
  }
}
