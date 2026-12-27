import 'package:timezone/timezone.dart' as tz;

import 'family_clock.dart';
import 'zone_names.dart';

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

/// Zones by abbreviation, difference from GMT or part of a name.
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
    // Fewer letters would list many zones above the places.
    if (query.length > 3)
      for (final MapEntry(key: name, value: ids) in zonesByName.entries)
        if (name.toLowerCase().startsWith(query) ||
            _startsAWord(name.toLowerCase().replaceAll(_filler, ''), query))
          ...ids,
  ]);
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
