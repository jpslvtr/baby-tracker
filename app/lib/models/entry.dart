import 'package:cloud_firestore/cloud_firestore.dart';

import 'family_settings.dart';

const _mlPerOz = 29.5735;
const _ozPerMl = 0.033814;

class Volume {
  const Volume(this.amount, this.unit);

  final double amount;
  final VolumeUnit unit;

  double get oz => unit == VolumeUnit.oz ? amount : amount * _ozPerMl;
  double get ml => unit == VolumeUnit.ml ? amount : amount * _mlPerOz;

  Volume convertedTo(VolumeUnit target) =>
      Volume(target == VolumeUnit.oz ? oz : ml, target);

  String get label =>
      '${oz.toStringAsFixed(1)} oz / ${ml.toStringAsFixed(0)} ml';
}

enum MilkKind {
  breastMilk('Breast Milk'),
  formula('Formula');

  const MilkKind(this.stored);
  final String stored;
}

enum DiaperKind {
  pee('Pee'),
  poo('Poo'),
  mixed('Mixed');

  const DiaperKind(this.stored);
  final String stored;

  bool get hasPee => this != poo;
  bool get hasPoo => this != pee;
}

/// One logged event. The stored fields match the website's `entries` documents,
/// so both can read and write the same data.
sealed class Entry {
  const Entry({required this.id, required this.start, required this.notes});

  /// Empty until the entry is saved.
  final String id;
  final DateTime start;
  final String notes;

  String get title;

  Map<String, dynamic> toMap();

  Map<String, dynamic> _base(String type) => {
    'type': type,
    'startTime': Timestamp.fromDate(start),
    'endTime': null,
    'notes': notes,
  };

  /// Null for documents this version of the app does not understand.
  static Entry? tryParse(String id, Map<String, dynamic> map) {
    final startTime = map['startTime'];
    if (startTime is! Timestamp) return null;
    final start = startTime.toDate();
    final notes = map['notes'] is String ? map['notes'] as String : '';
    final amount = map['amount'];
    final volume = Volume(
      amount is num ? amount.toDouble() : 0,
      VolumeUnit.parse(map['unit']),
    );

    switch (map['type']) {
      case 'Feed':
        return BottleEntry(
          id: id,
          start: start,
          notes: notes,
          kind: map['subType'] == MilkKind.formula.stored
              ? MilkKind.formula
              : MilkKind.breastMilk,
          volume: volume,
          brand: map['formulaType'] is String ? map['formulaType'] : null,
        );
      case 'Breast Feed':
        return BreastFeedEntry(id: id, start: start, notes: notes);
      case 'Diaper':
        for (final kind in DiaperKind.values) {
          if (kind.stored == map['diaperType']) {
            return DiaperEntry(id: id, start: start, notes: notes, kind: kind);
          }
        }
        return null;
      case 'Pump':
        return PumpEntry(id: id, start: start, notes: notes, volume: volume);
      case 'Solids':
        return SolidsEntry(id: id, start: start, notes: notes);
      case 'Sleep':
        final end = map['endTime'];
        return SleepEntry(
          id: id,
          start: start,
          notes: notes,
          end: end is Timestamp ? end.toDate() : null,
        );
      default:
        return null;
    }
  }
}

class BottleEntry extends Entry {
  const BottleEntry({
    super.id = '',
    required super.start,
    super.notes = '',
    required this.kind,
    required this.volume,
    this.brand,
  });

  final MilkKind kind;
  final Volume volume;
  final String? brand;

  @override
  String get title => 'Bottle - ${kind.stored}';

  @override
  Map<String, dynamic> toMap() => {
    ..._base('Feed'),
    'subType': kind.stored,
    'amount': volume.amount,
    'unit': volume.unit.name,
    'formulaType': brand,
  };
}

/// Read only: the website shows these, but no longer offers them.
class BreastFeedEntry extends Entry {
  const BreastFeedEntry({
    super.id = '',
    required super.start,
    super.notes = '',
  });

  @override
  String get title => 'Breast Feed';

  @override
  Map<String, dynamic> toMap() => _base('Breast Feed');
}

class DiaperEntry extends Entry {
  const DiaperEntry({
    super.id = '',
    required super.start,
    super.notes = '',
    required this.kind,
  });

  final DiaperKind kind;

  @override
  String get title => 'Diaper';

  @override
  Map<String, dynamic> toMap() => {
    ..._base('Diaper'),
    'diaperType': kind.stored,
  };
}

class PumpEntry extends Entry {
  const PumpEntry({
    super.id = '',
    required super.start,
    super.notes = '',
    required this.volume,
  });

  final Volume volume;

  @override
  String get title => 'Pump';

  @override
  Map<String, dynamic> toMap() => {
    ..._base('Pump'),
    'amount': volume.amount,
    'unit': volume.unit.name,
  };
}

class SolidsEntry extends Entry {
  const SolidsEntry({super.id = '', required super.start, super.notes = ''});

  @override
  String get title => 'Solids';

  @override
  Map<String, dynamic> toMap() => _base('Solids');
}

class SleepEntry extends Entry {
  const SleepEntry({
    super.id = '',
    required super.start,
    super.notes = '',
    this.end,
  });

  /// Null while the baby is still asleep.
  final DateTime? end;

  @override
  String get title => 'Sleep';

  @override
  Map<String, dynamic> toMap() => {
    ..._base('Sleep'),
    'endTime': end == null ? null : Timestamp.fromDate(end!),
  };
}
