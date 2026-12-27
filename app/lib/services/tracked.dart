import '../models/entry.dart';
import '../models/family_settings.dart';

/// Everything a widget can show. The names match Tracked in Swift.
enum Tracked {
  sleep(_sleeps),
  sleepToday(_sleeps),
  diaper(_diapers),
  pee(_diapers),
  poo(_diapers),
  bottle(_feeds),
  breastMilk(_feeds),
  formula(_feeds),
  solids((type: 'Solids', count: 1)),
  pump((type: 'Pump', count: 1)),
  vitaminD(null);

  const Tracked(this.source);

  /// The newest entries to look through, or null when it has no entries. The
  /// counts leave room to find each kind of diaper and bottle, and to add up
  /// a day of sleep.
  final ({String type, int count})? source;

  static const _sleeps = (type: 'Sleep', count: 20);
  static const _diapers = (type: 'Diaper', count: 30);
  static const _feeds = (type: 'Feed', count: 30);

  static List<Tracked> offeredFor(FamilySettings settings) => [
    if (settings.sleep.isAddable) ...[sleep, sleepToday],
    if (settings.diapers.isAddable) ...[diaper, pee, poo],
    if (settings.anyBottleAddable) bottle,
    if (settings.breastMilk.isAddable && settings.formula.isAddable) ...[
      breastMilk,
      formula,
    ],
    if (settings.solids.isAddable) solids,
    if (settings.pumping.isAddable) pump,
    if (settings.vitaminD.isAddable) vitaminD,
  ];

  bool matches(Entry entry) => switch (this) {
    sleep || sleepToday => entry is SleepEntry,
    diaper => entry is DiaperEntry,
    pee => entry is DiaperEntry && entry.kind.hasPee,
    poo => entry is DiaperEntry && entry.kind.hasPoo,
    breastMilk => entry is BottleEntry && entry.kind == MilkKind.breastMilk,
    formula => entry is BottleEntry && entry.kind == MilkKind.formula,
    bottle => entry is BottleEntry,
    solids => entry is SolidsEntry,
    pump => entry is PumpEntry,
    vitaminD => false,
  };

  /// When it last started. [entries] are newest first.
  DateTime? latestIn(List<Entry> entries) =>
      entries.where(matches).firstOrNull?.start;
}
