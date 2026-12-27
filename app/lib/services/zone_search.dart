import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;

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

/// Zones found without looking up a place: by abbreviation, difference from
/// GMT or name.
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
        if (name.toLowerCase().startsWith(query)) ...ids,
  ]);
}

/// False for what cannot be a place, such as "EST" or "GMT+3". Two letters may
/// be a state.
bool isPlaceSearch(String typed) {
  final query = typed.trim().toLowerCase();
  if (query.length < 2 || _offset.hasMatch(query)) return false;
  return query.length == 2 ||
      !_nameById.keys.any((id) => _abbreviations(id).contains(query));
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

/// Zones of a city, state, country or zip code, which Apple looks up. Empty
/// when there is no such place. Throws a [PlatformException] while offline.
Future<List<String>> zonesOfPlace(String typed) async {
  final place = await _channel.invokeMapMethod<String, String>('find', typed);
  final zone = place?['zone'];
  if (zone == null || !tz.timeZoneDatabase.locations.containsKey(zone)) {
    return const [];
  }
  return onePerName(zonesByCountry[place?['wholeCountry']] ?? [zone]);
}
