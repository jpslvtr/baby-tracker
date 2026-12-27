/// on: can be added and shows everywhere.
/// archived: turned off after it was in use, so past entries still show.
/// off: never used, so hidden everywhere.
/// People only see on and off. The app picks which kind of off applies.
enum FeatureState {
  on,
  archived,
  off;

  static FeatureState parse(Object? value, FeatureState fallback) =>
      FeatureState.values.asNameMap()[value] ?? fallback;

  bool get isAddable => this == on;
  bool get isVisible => this != off;

  /// Archived features only show stats for periods that have entries.
  bool showsStat(num value) => this == on || (this == archived && value > 0);
}

enum VolumeUnit {
  oz,
  ml;

  static VolumeUnit parse(Object? value) => value == 'ml' ? ml : oz;
}

enum Weekday {
  sunday('Sunday'),
  monday('Monday'),
  tuesday('Tuesday'),
  wednesday('Wednesday'),
  thursday('Thursday'),
  friday('Friday'),
  saturday('Saturday');

  const Weekday(this.label);
  final String label;

  Weekday get previous => values[(index - 1) % values.length];
}

/// A calendar day with no time or zone attached.
class CalendarDay implements Comparable<CalendarDay> {
  CalendarDay(int year, int month, int day)
    : _utc = DateTime.utc(year, month, day);

  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  Weekday get weekday => Weekday.values[_utc.weekday % 7];

  CalendarDay addDays(int days) =>
      CalendarDay(_utc.year, _utc.month, _utc.day + days);

  /// The first day of this day's week, when weeks begin on [first].
  CalendarDay weekStart(Weekday first) =>
      addDays(-((weekday.index - first.index) % 7));

  int daysUntil(CalendarDay other) => other._utc.difference(_utc).inDays;

  static CalendarDay? tryParse(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return null;
    final day = CalendarDay(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
    return day.toString() == value ? day : null;
  }

  @override
  int compareTo(CalendarDay other) => _utc.compareTo(other._utc);

  bool operator <(CalendarDay other) => compareTo(other) < 0;
  bool operator <=(CalendarDay other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) => other is CalendarDay && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  @override
  String toString() =>
      '$year-${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}

class FamilySettings {
  const FamilySettings({
    required this.babyName,
    required this.birthDate,
    required this.timeZone,
    this.unit = VolumeUnit.oz,
    this.diapers = FeatureState.on,
    this.breastMilk = FeatureState.on,
    this.formula = FeatureState.on,
    this.solids = FeatureState.off,
    this.sleep = FeatureState.on,
    this.pumping = FeatureState.off,
    this.vitaminD = FeatureState.off,
    this.brands = const [],
    this.pastBrands = const [],
    this.dayStartHour = 7,
    this.nightStartHour = 19,
    this.nextFeedHours,
    this.nextPumpHours = 4,
  });

  final String babyName;
  final CalendarDay birthDate;
  final String timeZone;
  final VolumeUnit unit;
  final FeatureState diapers;
  final FeatureState breastMilk;
  final FeatureState formula;
  final FeatureState solids;
  final FeatureState sleep;
  final FeatureState pumping;
  final FeatureState vitaminD;
  final List<String> brands;
  final List<String> pastBrands;
  final int dayStartHour;
  final int nightStartHour;

  /// Null hides the projected feed times.
  final double? nextFeedHours;
  final double nextPumpHours;

  /// A name that already ends in s takes only the apostrophe: James' Day.
  String get title {
    final name = babyName.trim();
    if (name.isEmpty) return 'Burp Log';
    final ending = name.toLowerCase().endsWith('s') ? "'" : "'s";
    return '$name$ending Day';
  }

  bool get anyBottleAddable => breastMilk.isAddable || formula.isAddable;
  bool get anyBottleVisible => breastMilk.isVisible || formula.isVisible;

  /// Null when the stored settings are missing what the app cannot default.
  static FamilySettings? tryParse(Map<String, dynamic>? map) {
    final birthDate = CalendarDay.tryParse(map?['birthDate']);
    final timeZone = map?['timeZone'];
    if (map == null || birthDate == null || timeZone is! String) return null;

    List<String> strings(Object? value) =>
        value is List ? value.whereType<String>().toList() : const [];
    int hour(Object? value, int fallback) =>
        value is int && value >= 0 && value <= 23 ? value : fallback;
    double? interval(Object? value) =>
        value is num && value > 0 && value <= 24 ? value.toDouble() : null;

    final dayStart = hour(map['dayStartHour'], 7);
    final nightStart = hour(map['nightStartHour'], 19);
    final hoursValid = dayStart < nightStart;

    return FamilySettings(
      babyName: map['babyName'] is String ? map['babyName'] as String : '',
      birthDate: birthDate,
      timeZone: timeZone,
      unit: VolumeUnit.parse(map['unit']),
      diapers: FeatureState.parse(map['diapers'], FeatureState.on),
      breastMilk: FeatureState.parse(map['breastMilk'], FeatureState.on),
      formula: FeatureState.parse(map['formula'], FeatureState.on),
      solids: FeatureState.parse(map['solids'], FeatureState.off),
      sleep: FeatureState.parse(map['sleep'], FeatureState.on),
      pumping: FeatureState.parse(map['pumping'], FeatureState.off),
      vitaminD: FeatureState.parse(map['vitaminD'], FeatureState.off),
      brands: strings(map['brands']),
      pastBrands: strings(map['pastBrands']),
      dayStartHour: hoursValid ? dayStart : 7,
      nightStartHour: hoursValid ? nightStart : 19,
      nextFeedHours: interval(map['nextFeedHours']),
      nextPumpHours: interval(map['nextPumpHours']) ?? 4,
    );
  }

  Map<String, dynamic> toMap() => {
    'babyName': babyName,
    'birthDate': birthDate.toString(),
    'timeZone': timeZone,
    'unit': unit.name,
    'diapers': diapers.name,
    'breastMilk': breastMilk.name,
    'formula': formula.name,
    'solids': solids.name,
    'sleep': sleep.name,
    'pumping': pumping.name,
    'vitaminD': vitaminD.name,
    'brands': brands,
    'pastBrands': pastBrands,
    'dayStartHour': dayStartHour,
    'nightStartHour': nightStartHour,
    'nextFeedHours': nextFeedHours,
    'nextPumpHours': nextPumpHours,
  };
}
