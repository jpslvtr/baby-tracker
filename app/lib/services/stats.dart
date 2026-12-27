import '../models/entry.dart';
import '../models/family_settings.dart';
import 'family_clock.dart';

class Totals {
  double breastMilkOz = 0;
  double formulaOz = 0;
  double pumpedOz = 0;
  int bottles = 0;
  int solids = 0;
  int pee = 0;
  int poo = 0;
  int mixed = 0;
  int diapers = 0;
  int pumps = 0;
  int sleeps = 0;

  double get milkOz => breastMilkOz + formulaOz;
  int get feeds => bottles + solids;

  void add(Entry entry) {
    switch (entry) {
      case BottleEntry(:final kind, :final volume):
        bottles++;
        if (kind == MilkKind.formula) {
          formulaOz += volume.oz;
        } else {
          breastMilkOz += volume.oz;
        }
      case BreastFeedEntry():
        bottles++;
      case DiaperEntry(:final kind):
        diapers++;
        if (kind.hasPee) pee++;
        if (kind.hasPoo) poo++;
        if (kind == DiaperKind.mixed) mixed++;
      case PumpEntry(:final volume):
        pumps++;
        pumpedOz += volume.oz;
      case SolidsEntry():
        solids++;
      case SleepEntry():
        sleeps++;
    }
  }

  static Totals of(Iterable<Entry> entries) {
    final totals = Totals();
    entries.forEach(totals.add);
    return totals;
  }
}

Map<CalendarDay, Totals> totalsByDay(
  Iterable<Entry> entries,
  FamilyClock clock,
) {
  final byDay = <CalendarDay, Totals>{};
  for (final entry in entries) {
    byDay.putIfAbsent(clock.dayOf(entry.start), Totals.new).add(entry);
  }
  return byDay;
}

/// A sleep still open after this long was probably never ended.
const longestOpenSleep = Duration(hours: 24);

typedef SleepTotal = ({Duration duration, int count});

/// Sleep between two moments. Overlapping sleeps, as when both parents log the
/// same nap, count once. A sleep in progress counts up to [now].
SleepTotal sleepBetween(
  Iterable<Entry> entries,
  DateTime from,
  DateTime to,
  DateTime now,
) {
  final spans = <({DateTime start, DateTime end})>[];
  for (final sleep in entries.whereType<SleepEntry>()) {
    final isForgotten = now.difference(sleep.start) >= longestOpenSleep;
    final end = sleep.end ?? (isForgotten ? sleep.start : now);
    final start = sleep.start.isBefore(from) ? from : sleep.start;
    final stop = end.isAfter(to) ? to : end;
    if (stop.isAfter(start)) spans.add((start: start, end: stop));
  }
  spans.sort((a, b) => a.start.compareTo(b.start));

  var duration = Duration.zero;
  var count = 0;
  var countedTo = from;
  for (final (:start, :end) in spans) {
    if (count == 0 || !start.isBefore(countedTo)) count++;
    final uncounted = start.isBefore(countedTo) ? countedTo : start;
    if (end.isAfter(uncounted)) {
      duration += end.difference(uncounted);
      countedTo = end;
    }
  }
  return (duration: duration, count: count);
}

/// Sleep from the evening before [first] to the evening of [last], so each
/// night belongs to the day it ends on. This matches the website.
SleepTotal sleepForDays(
  Iterable<Entry> entries,
  CalendarDay first,
  CalendarDay last,
  FamilyClock clock,
  FamilySettings settings,
) => sleepBetween(
  entries,
  clock.instantAt(first.addDays(-1), hour: settings.nightStartHour),
  clock.instantAt(last, hour: settings.nightStartHour),
  DateTime.now(),
);

/// Today's sleep since the day started, counting a sleep still in progress.
Duration napTime(
  Iterable<Entry> entries,
  DateTime now,
  FamilyClock clock,
  FamilySettings settings,
) => sleepBetween(
  entries,
  clock.instantAt(clock.dayOf(now), hour: settings.dayStartHour),
  now,
  now,
).duration;

/// The sleeps in progress, newest first, from [sleeps] in the same order. One
/// that was never ended does not hold up newer sleeps.
List<SleepEntry> openSleeps(List<Entry> sleeps, DateTime now) => [
  for (final (index, sleep) in sleeps.whereType<SleepEntry>().indexed)
    if (sleep.end == null &&
        (index == 0 || now.difference(sleep.start) < longestOpenSleep))
      sleep,
];

/// When the baby last woke up. Overlapping sleeps can end in a different order
/// than they start.
DateTime? lastWoke(Iterable<Entry> sleeps) => sleeps
    .whereType<SleepEntry>()
    .map((sleep) => sleep.end)
    .nonNulls
    .fold(null, (last, end) => last == null || end.isAfter(last) ? end : last);

/// When the next three are due after [last]. Once overdue, the first is due
/// now, and the others count from [now].
List<String> nextTimes(
  DateTime last,
  double hours,
  DateTime now,
  FamilyClock clock,
) {
  final step = Duration(minutes: (hours * 60).round());
  final isOverdue = last.add(step).isBefore(now);
  return [
    if (isOverdue) 'in the next minute' else clock.time(last.add(step)),
    for (var i = 1; i <= 2; i++)
      clock.time(isOverdue ? now.add(step * i) : last.add(step * (i + 1))),
  ];
}
