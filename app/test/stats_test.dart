import 'dart:convert';
import 'dart:io';

import 'package:burp_log/models/entry.dart';
import 'package:burp_log/models/entry_filter.dart';
import 'package:burp_log/models/family_settings.dart';
import 'package:burp_log/services/export.dart';
import 'package:burp_log/services/family_clock.dart';
import 'package:burp_log/services/places.dart';
import 'package:burp_log/services/stats.dart';
import 'package:burp_log/services/zone_names.dart';
import 'package:burp_log/services/zone_search.dart';
import 'package:burp_log/services/tracked.dart';
import 'package:burp_log/widgets/entry_form.dart';
import 'package:burp_log/widgets/stat_group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

void main() {
  zones.initializeTimeZones();
  final clock = FamilyClock('America/New_York');
  final settings = FamilySettings(
    babyName: '',
    birthDate: CalendarDay(2026, 1, 1),
    timeZone: 'America/New_York',
  );
  DateTime at(int month, int day, int hour, [int minute = 0]) => clock
      .instantAt(CalendarDay(2026, month, day), hour: hour, minute: minute);

  test('widgets time what the app times', () {
    final now = DateTime.utc(2026, 1, 2, 12);
    DateTime ago(int hours) => now.subtract(Duration(hours: hours));
    DiaperEntry diaper(int hours, DiaperKind kind) =>
        DiaperEntry(start: ago(hours), kind: kind);

    final diapers = [
      diaper(1, DiaperKind.pee),
      diaper(2, DiaperKind.mixed),
      diaper(3, DiaperKind.poo),
    ];
    expect(Tracked.diaper.latestIn(diapers), ago(1));
    expect(Tracked.pee.latestIn(diapers), ago(1));
    expect(Tracked.poo.latestIn(diapers), ago(2));
    expect(Tracked.poo.latestIn([diapers.first]), isNull);

    BottleEntry bottle(int hours, MilkKind kind) => BottleEntry(
      start: ago(hours),
      kind: kind,
      volume: const Volume(4, VolumeUnit.oz),
    );
    final bottles = [
      bottle(1, MilkKind.formula),
      bottle(3, MilkKind.breastMilk),
    ];
    expect(Tracked.bottle.latestIn(bottles), ago(1));
    expect(Tracked.formula.latestIn(bottles), ago(1));
    expect(Tracked.breastMilk.latestIn(bottles), ago(3));
  });

  test('widgets offer only what is turned on', () {
    FamilySettings tracking({
      FeatureState breastMilk = FeatureState.on,
      FeatureState vitaminD = FeatureState.archived,
    }) => FamilySettings(
      babyName: '',
      birthDate: CalendarDay(2026, 1, 1),
      timeZone: 'America/New_York',
      breastMilk: breastMilk,
      pumping: FeatureState.archived,
      vitaminD: vitaminD,
    );
    expect(Tracked.offeredFor(tracking(breastMilk: FeatureState.archived)), [
      Tracked.sleep,
      Tracked.sleepToday,
      Tracked.diaper,
      Tracked.pee,
      Tracked.poo,
      Tracked.bottle,
    ]);
    expect(
      Tracked.offeredFor(tracking(vitaminD: FeatureState.on)),
      containsAll([Tracked.breastMilk, Tracked.formula, Tracked.vitaminD]),
    );
  });

  test('turning everything off leaves nothing to add or time', () {
    final stored = {
      ...settings.toMap(),
      for (final feature in [
        'diapers', 'breastMilk', 'formula', 'solids', 'sleep', 'pumping',
        'vitaminD', //
      ])
        feature: 'archived',
    };
    final off = FamilySettings.tryParse(stored)!;
    expect(EntryKind.addable(off), isEmpty);
    expect(Tracked.offeredFor(off), isEmpty);
    expect(EntryFilter.pee.isOffered(off), isTrue);
  });

  test('families saved before diapers could be turned off keep them on', () {
    final stored = settings.toMap()..remove('diapers');
    expect(FamilySettings.tryParse(stored)!.diapers, FeatureState.on);
  });

  test('the title names the baby', () {
    String titleFor(String name) => FamilySettings(
      babyName: name,
      birthDate: CalendarDay(2026, 1, 1),
      timeZone: 'America/New_York',
    ).title;

    expect(titleFor(''), 'Burp Log');
    expect(titleFor('  '), 'Burp Log');
    expect(titleFor('Robin'), "Robin's Day");
    expect(titleFor(' Robin '), "Robin's Day");
    expect(titleFor('James'), "James' Day");
    expect(titleFor('ROSS'), "ROSS' Day");
    expect(titleFor('Max'), "Max's Day");
    expect(titleFor('Alice'), "Alice's Day");
    expect(titleFor('민준'), "민준's Day");
  });

  test('calendar days reject dates that do not exist', () {
    expect(CalendarDay.tryParse('2026-02-30'), isNull);
    expect(CalendarDay.tryParse('2026-2-3'), isNull);
    expect('${CalendarDay.tryParse('2028-02-29')}', '2028-02-29');
  });

  test('weeks start on the chosen day', () {
    // A Thursday.
    final day = CalendarDay(2026, 12, 24);
    expect('${day.weekStart(Weekday.sunday)}', '2026-12-20');
    expect('${day.weekStart(Weekday.monday)}', '2026-12-21');
    expect('${day.weekStart(Weekday.thursday)}', '2026-12-24');
    expect('${day.weekStart(Weekday.friday)}', '2026-12-18');
    expect(Weekday.sunday.previous, Weekday.saturday);
  });

  test('an export lists each entry with its own fields', () {
    final json = jsonDecode(
      exportJson(
        [
          BottleEntry(
            start: DateTime.utc(2026, 6, 1, 9),
            kind: MilkKind.formula,
            volume: const Volume(4, VolumeUnit.oz),
            notes: 'half "asleep"',
          ),
          SleepEntry(start: DateTime.utc(2026, 6, 1, 8)),
        ],
        [CalendarDay(2026, 6, 1)],
      ),
    );
    expect(json, [
      {
        'type': 'Feed',
        'subType': 'Formula',
        'startTime': '2026-06-01T09:00:00.000Z',
        'amount': 4,
        'unit': 'oz',
        'notes': 'half "asleep"',
      },
      {
        'type': 'Sleep',
        'startTime': '2026-06-01T08:00:00.000Z',
        'endTime': null,
        'notes': '',
      },
      {'type': 'Vitamin D', 'date': '2026-06-01'},
    ]);
  });

  test('a late evening belongs to the local day, not the UTC one', () {
    final late = DateTime.utc(2026, 7, 2, 3, 30);
    expect('${clock.dayOf(late)}', '2026-07-01');
    expect(clock.time(late), '11:30 PM');
  });

  SleepTotal sleepOn(List<Entry> sleeps, int month, int day) {
    final date = CalendarDay(2026, month, day);
    return sleepForDays(sleeps, date, date, clock, settings);
  }

  test('a night counts once, toward the day it ends on', () {
    final sleeps = [SleepEntry(start: at(6, 1, 20), end: at(6, 2, 6))];
    expect(sleepOn(sleeps, 6, 1).duration, Duration.zero);
    expect(sleepOn(sleeps, 6, 2), (
      duration: const Duration(hours: 10),
      count: 1,
    ));
    expect(
      sleepForDays(
        sleeps,
        CalendarDay(2026, 6, 1),
        CalendarDay(2026, 6, 3),
        clock,
        settings,
      ).duration,
      const Duration(hours: 10),
    );
  });

  test('the days add up to the total for all of them', () {
    final sleeps = [
      for (var day = 1; day <= 7; day++) ...[
        SleepEntry(start: at(6, day, 18), end: at(6, day, 21)),
        SleepEntry(start: at(6, day, 23), end: at(6, day + 1, 6)),
      ],
    ];
    final days = [
      for (var day = 2; day <= 6; day++) sleepOn(sleeps, 6, day).duration,
    ];
    expect(
      days.reduce((a, b) => a + b),
      sleepForDays(
        sleeps,
        CalendarDay(2026, 6, 2),
        CalendarDay(2026, 6, 6),
        clock,
        settings,
      ).duration,
    );
  });

  test('sleep is measured in real hours when the clocks change', () {
    final sleeps = [SleepEntry(start: at(3, 7, 22), end: at(3, 8, 6))];
    expect(sleepOn(sleeps, 3, 8).duration, const Duration(hours: 7));
  });

  test('a sleep in progress counts up to now, unless it was forgotten', () {
    final sleeps = [SleepEntry(start: at(6, 1, 13))];
    SleepTotal until(DateTime now) =>
        sleepBetween(sleeps, at(5, 31, 19), at(6, 30, 19), now);
    expect(until(at(6, 1, 14)).duration, const Duration(hours: 1));
    expect(until(at(6, 2, 13)), (duration: Duration.zero, count: 0));
  });

  test('a sleep both parents logged counts once', () {
    final sleeps = [
      SleepEntry(start: at(6, 1, 13, 10), end: at(6, 1, 14)),
      SleepEntry(start: at(6, 1, 13), end: at(6, 1, 14, 30)),
    ];
    expect(sleepOn(sleeps, 6, 1), (
      duration: const Duration(minutes: 90),
      count: 1,
    ));
    expect(lastWoke(sleeps), at(6, 1, 14, 30));
  });

  test('sleep time today starts with the day', () {
    final sleeps = [SleepEntry(start: at(5, 31, 20), end: at(6, 1, 8))];
    expect(
      napTime(sleeps, at(6, 1, 9), clock, settings),
      const Duration(hours: 1),
    );
    expect(napTime(sleeps, at(6, 1, 5), clock, settings), Duration.zero);
  });

  test('every sleep in progress can be ended, but not a forgotten one', () {
    final now = at(6, 5, 12);
    final open = SleepEntry(id: 'open', start: at(6, 5, 11));
    final other = SleepEntry(id: 'other', start: at(6, 5, 10, 50));
    final forgotten = SleepEntry(id: 'forgotten', start: at(6, 1, 9));
    expect(openSleeps([open, other, forgotten], now), [open, other]);
    expect(openSleeps([forgotten], now), [forgotten]);
  });

  test('mixed diapers count as both pee and poo', () {
    final totals = Totals.of([
      for (final kind in DiaperKind.values)
        DiaperEntry(start: at(6, 1, 9), kind: kind),
    ]);
    expect(
      (totals.diapers, totals.pee, totals.poo, totals.mixed),
      (3, 2, 2, 1),
    );
  });

  test('bottles in ml and oz add up together', () {
    final totals = Totals.of([
      BottleEntry(
        start: at(6, 1, 9),
        kind: MilkKind.formula,
        volume: const Volume(4, VolumeUnit.oz),
      ),
      BottleEntry(
        start: at(6, 1, 12),
        kind: MilkKind.breastMilk,
        volume: const Volume(100, VolumeUnit.ml),
      ),
    ]);
    expect(totals.milkOz, closeTo(7.3814, 0.0001));
  });

  test('next times count from now once overdue', () {
    final last = at(6, 1, 9);
    expect(nextTimes(last, 3, at(6, 1, 10), clock), [
      '12:00 PM',
      '3:00 PM',
      '6:00 PM',
    ]);
    expect(nextTimes(last, 3, at(6, 1, 13), clock), [
      'in the next minute',
      '4:00 PM',
      '7:00 PM',
    ]);
  });

  test('a filtered summary shows only what the filter covers', () {
    final totals = Totals.of([
      BottleEntry(
        start: at(6, 1, 9),
        kind: MilkKind.formula,
        volume: const Volume(4, VolumeUnit.oz),
      ),
    ]);
    List<String> labels(EntryFilter filter) => [
      for (final (label, _) in feedLines(totals, settings, filter: filter))
        label,
    ];
    expect(labels(EntryFilter.formula), ['Number of Feeds', 'Formula']);
    expect(labels(EntryFilter.bottles), [
      'Number of Feeds',
      'Breast Milk',
      'Formula',
      'Total Milk Volume',
    ]);
  });

  test('entries are stored with the fields that past ones have', () {
    final entry = BottleEntry(
      start: at(6, 1, 9),
      notes: 'Brand\nnote',
      kind: MilkKind.formula,
      volume: const Volume(4.5, VolumeUnit.oz),
      brand: 'Brand',
    );
    final map = entry.toMap();
    expect(map.keys.toSet(), {
      'type', 'subType', 'startTime', 'endTime', 'amount', 'unit',
      'formulaType', 'notes', //
    });
    final parsed = Entry.tryParse('id', map)! as BottleEntry;
    expect(
      (parsed.brand, parsed.volume.amount, parsed.kind),
      ('Brand', 4.5, MilkKind.formula),
    );
  });

  test('unknown or broken documents are skipped', () {
    expect(Entry.tryParse('id', {'type': 'Diaper'}), isNull);
    expect(FamilySettings.tryParse({'birthDate': 'soon'}), isNull);
  });

  test('settings survive a round trip', () {
    final saved = FamilySettings.tryParse(settings.toMap())!;
    expect(saved.toMap(), settings.toMap());
  });

  test('time zones are found by abbreviation, offset and name', () {
    List<String> names(String typed) => [...knownZones(typed).map(zoneName)];
    expect(names('EST').first, 'Eastern Time');
    expect(names('edt').first, 'Eastern Time');
    expect(names('PT'), ['Pacific Time']);
    expect(names('IST'), containsAll(['India Standard Time', 'Israel Time']));
    expect(names('GMT+5:30'), ['India Standard Time']);
    expect(names('utc -10'), contains('Hawaii Time'));
    expect(names('east'), containsAll(['Eastern Time', 'East Africa Time']));
    expect(names('africa'), contains('East Africa Time'));
    expect(names('timo'), ['Timor-Leste Time']);
    expect(names('new'), isEmpty);
    expect(names('10001'), isEmpty);
    expect(zoneLabel('Africa/Nairobi'), 'EAT');
    expect(zoneLabel('America/Sao_Paulo'), 'GMT-3');
    expect(zoneDetail('Africa/Nairobi'), 'EAT, GMT+3');
    expect(zoneDetail('Africa/Abidjan'), 'GMT');
    expect(zoneDetail('America/Sao_Paulo'), 'GMT-3');
    expect(zoneOffset('Asia/Kolkata'), 'GMT+5:30');
    expect(zoneOffset('Africa/Abidjan'), 'GMT');
  });

  test('every place under one time zone name keeps the same clock', () {
    List<Duration> clock(String id) => [
      for (final month in [1, 7])
        tz.TZDateTime(tz.getLocation(id), 2027, month).timeZoneOffset,
    ];
    for (final MapEntry(key: name, value: ids) in zonesByName.entries) {
      for (final id in ids) {
        expect(clock(id), clock(ids.first), reason: '$name: $id');
      }
    }
  });

  test('every listed time zone exists', () {
    for (final id in [for (final ids in zonesByName.values) ...ids]) {
      expect(tz.timeZoneDatabase.locations, contains(id));
    }
  });

  group('places', () {
    final file = File('assets/places.txt').readAsStringSync();
    final places = Places.parse(file);
    String? first(String typed) => places.find(typed).firstOrNull?.label;

    test('are found from part of a name, the biggest first', () {
      expect(first('new york'), 'New York City, NY, United States');
      expect(first('los an'), 'Los Angeles, CA, United States');
      expect(first('nairo'), 'Nairobi, Kenya');
      expect(first('sao pau'), 'São Paulo, Brazil');
      expect(first('90210'), '90210, Beverly Hills, CA, United States');
      expect(first('brazi'), 'Brazil');
      expect(first('texas'), 'Texas, United States');
    });

    test('are found by short names, and with a state or country', () {
      expect(first('LA'), 'Los Angeles, CA, United States');
      expect(first('nyc'), 'New York City, NY, United States');
      expect(first('uk'), 'United Kingdom');
      expect(first('korea'), 'South Korea');
      expect(first('bombay'), 'Mumbai, Maharashtra, India');
      expect(first('st louis'), 'St. Louis, MO, United States');
      expect(first('Portland, ME'), 'Portland, ME, United States');
      expect(first('portland or'), 'Portland, OR, United States');
      expect(first('paris tex'), 'Paris, TX, United States');
      expect(first('Coeur d\u2019Alene'), "Coeur d'Alene, ID, United States");
    });

    test('are not found by anything else', () {
      expect(
        places.find('new york').map((place) => place.label),
        isNot(contains('Jakarta, Indonesia')),
      );
      for (final typed in ['', ' ', 'qzxqzx', 'GMT+3', '+3', '\t']) {
        expect(places.find(typed), isEmpty, reason: typed);
      }
    });

    test('keep the right zone near a border', () {
      const zones = {
        '79901': 'America/Denver', // El Paso
        '32501': 'America/Chicago', // Pensacola
        '47710': 'America/Chicago', // Evansville
        '97914': 'America/Boise', // Ontario, Oregon
        '83814': 'America/Los_Angeles', // Coeur d'Alene
        '85001': 'America/Phoenix',
        '96813': 'Pacific/Honolulu',
      };
      for (final MapEntry(key: zip, value: zone) in zones.entries) {
        expect(places.find(zip).single.zones, [zone], reason: zip);
      }
    });

    test('all have zones with a known name', () {
      final header = jsonDecode(file.split('\n').first) as Map;
      final named = {for (final ids in zonesByName.values) ...ids};
      expect(named, containsAll(header['zones'] as List));
    });
  });
}
