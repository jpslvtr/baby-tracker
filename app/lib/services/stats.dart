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

/// A day's sleep runs from the evening before to the morning after, so one
/// night counts toward both days it touches. This matches the website.
Duration sleepForDay(
  Iterable<Entry> entries,
  CalendarDay day,
  FamilyClock clock,
  FamilySettings settings,
) {
  final from = clock.instantAt(day.addDays(-1), hour: settings.nightStartHour);
  final to = clock.instantAt(day.addDays(1), hour: settings.dayStartHour);
  var total = Duration.zero;
  for (final sleep in entries.whereType<SleepEntry>()) {
    final end = sleep.end;
    if (end == null) continue;
    final start = sleep.start.isBefore(from) ? from : sleep.start;
    final stop = end.isAfter(to) ? to : end;
    if (stop.isAfter(start)) total += stop.difference(start);
  }
  return total;
}

/// Today's sleep since the day started, counting a sleep still in progress.
Duration napTime(
  Iterable<Entry> entries,
  DateTime now,
  FamilyClock clock,
  FamilySettings settings,
) {
  final dayStart = clock.instantAt(
    clock.dayOf(now),
    hour: settings.dayStartHour,
  );
  var total = Duration.zero;
  for (final sleep in entries.whereType<SleepEntry>()) {
    if (sleep.start.isBefore(dayStart)) continue;
    total += (sleep.end ?? now).difference(sleep.start);
  }
  return total;
}

/// The next three times after [last]. Once overdue, they count from [now].
List<DateTime> projectedTimes(DateTime last, double hours, DateTime now) {
  final step = Duration(minutes: (hours * 60).round());
  final base = last.add(step).isBefore(now) ? now : last;
  return [for (var i = 1; i <= 3; i++) base.add(step * i)];
}
