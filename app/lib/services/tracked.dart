import '../models/entry.dart';
import '../models/family_settings.dart';

/// When something last happened. For sleep, that is when the last one ended,
/// or began if it is still going.
typedef Latest = ({DateTime? since, bool isOngoing});

/// What the Add screen and the Home Screen widgets time. The names match
/// Tracked in Swift.
enum Tracked {
  sleep('Sleep', 1),
  pee('Diaper', 30),
  poo('Diaper', 30),
  bottle('Feed', 1),
  solids('Solids', 1),
  pump('Pump', 1);

  const Tracked(this.storedType, this.count);

  final String storedType;

  /// How many of the newest entries to look through.
  final int count;

  static List<Tracked> shownFor(FamilySettings settings) => [
    if (settings.sleep.isAddable) sleep,
    pee,
    poo,
    if (settings.anyBottleAddable) bottle,
    if (settings.solids.isAddable) solids,
    if (settings.pumping.isAddable) pump,
  ];

  /// [entries] are of [storedType], newest first.
  Latest latestIn(List<Entry> entries) {
    final entry = switch (this) {
      pee =>
        entries
            .whereType<DiaperEntry>()
            .where((e) => e.kind.hasPee)
            .firstOrNull,
      poo =>
        entries
            .whereType<DiaperEntry>()
            .where((e) => e.kind.hasPoo)
            .firstOrNull,
      _ => entries.firstOrNull,
    };
    final end = entry is SleepEntry ? entry.end : null;
    return (
      since: end ?? entry?.start,
      isOngoing: entry is SleepEntry && end == null,
    );
  }
}
