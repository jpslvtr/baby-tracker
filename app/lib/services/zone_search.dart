import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;

import 'family_clock.dart';
import 'zone_names.dart';

const _channel = MethodChannel('burplog/places');

final _nameById = {
  for (final MapEntry(key: name, value: ids) in zonesByName.entries)
    for (final id in ids) id: name,
};

/// Such as "Eastern Time".
String zoneName(String id) =>
    _nameById[id] ?? id.split('/').last.replaceAll('_', ' ');

/// The time difference today, such as "GMT-5" or "GMT+5:30".
String zoneOffset(String id) {
  final minutes = _offsetMinutes(id);
  if (minutes == 0) return 'GMT';
  final size = minutes.abs();
  final past = size % 60 == 0 ? '' : ':${'${size % 60}'.padLeft(2, '0')}';
  return 'GMT${minutes < 0 ? '-' : '+'}${size ~/ 60}$past';
}

/// Such as "EST", or "GMT-3" for zones without letters of their own.
String zoneLabel(String id) {
  final letters = zoneAbbreviation(id);
  return RegExp(r'^[A-Z]+$').hasMatch(letters) ? letters : zoneOffset(id);
}

/// Such as "EST, GMT-5".
String zoneDetail(String id) => {zoneLabel(id), zoneOffset(id)}.join(', ');

int _offsetMinutes(String id) =>
    tz.getLocation(id).currentTimeZone.offset.inMinutes;

/// Leaves out zones whose name is already listed.
List<String> onePerName(Iterable<String> ids) {
  final names = <String>{};
  return [
    for (final id in ids)
      if (names.add(zoneName(id))) id,
  ];
}

final _offset = RegExp(r'^(?:gmt|utc)? *([+-]) *(\d{1,2})(?::?(\d{2}))?$');

const _shortNames = {
  'et': 'Eastern Time',
  'ct': 'Central Time',
  'mt': 'Mountain Time',
  'pt': 'Pacific Time',
};

/// Words that would match nearly every name.
final _filler = RegExp(r'( standard)? time\b|[()]');

/// Whether any word of [name] starts with [query].
bool _startsAWord(String name, String query) => ' $name'.contains(' $query');

/// Zones found without looking up a place: by abbreviation, difference from
/// GMT or part of a name.
List<String> knownZones(String typed) {
  final query = typed.trim().toLowerCase();
  if (query.isEmpty) return const [];
  if (_offset.firstMatch(query) case final match?) {
    final size = int.parse(match[2]!) * 60 + int.parse(match[3] ?? '0');
    final minutes = match[1] == '-' ? -size : size;
    return onePerName(
      _nameById.keys.where((id) => _offsetMinutes(id) == minutes),
    );
  }
  return onePerName([
    ..._nameById.keys.where((id) => _abbreviations(id).contains(query)),
    ...?zonesByName[_shortNames[query]],
    if (query.length > 2)
      for (final MapEntry(key: name, value: ids) in zonesByName.entries)
        if (name.toLowerCase().startsWith(query) ||
            _startsAWord(name.toLowerCase().replaceAll(_filler, ''), query))
          ...ids,
  ]);
}

/// Zones named after a big city, for when Apple cannot be reached.
List<String> zonesOfBigCities(String typed) {
  final query = typed.trim().toLowerCase();
  return onePerName([
    for (final id in _nameById.keys)
      if (_startsAWord(
        id.split('/').last.replaceAll('_', ' ').toLowerCase(),
        query,
      ))
        id,
  ]);
}

/// False for what cannot be a place, such as "GMT+3".
bool isPlaceSearch(String typed) {
  final query = typed.trim().toLowerCase();
  return query.length > 1 && !_offset.hasMatch(query);
}

/// Winter's and summer's, since people type either one all year.
Set<String> _abbreviations(String id) {
  final zone = tz.getLocation(id);
  final year = DateTime.now().year;
  return {
    for (final month in [1, 7])
      tz.TZDateTime(zone, year, month).timeZoneName.toLowerCase(),
  };
}

/// A city, state, country or zip code, as Apple writes it.
typedef Place = ({String title, String subtitle});

/// Places that start with what was typed. Throws a [PlatformException] while
/// offline.
Future<List<Place>> placesLike(String typed) async {
  final found = await _channel.invokeListMethod<Map<Object?, Object?>>(
    'suggest',
    typed.trim(),
  );
  return [
    for (final place in found ?? const <Map<Object?, Object?>>[])
      (
        title: place['title']! as String,
        subtitle: place['subtitle']! as String,
      ),
  ];
}

final _zonesByPlace = <Place, List<String>>{};

/// The zones of [place] when they were already looked up.
List<String>? knownZonesOf(Place place) => _zonesByPlace[place];

/// More than one for a country that spans several. Throws a
/// [PlatformException] while offline, or after too many lookups in a minute.
Future<List<String>> zonesOf(Place place) async {
  if (_zonesByPlace[place] case final zones?) return zones;
  final found = await _channel.invokeMapMethod<String, String>('zone', {
    'title': place.title,
    'subtitle': place.subtitle,
  });
  final zone = found?['zone'];
  return _zonesByPlace[place] = onePerName(
    zonesByCountry[found?['wholeCountry']] ??
        [
          if (zone != null && tz.timeZoneDatabase.locations.containsKey(zone))
            zone,
        ],
  );
}
