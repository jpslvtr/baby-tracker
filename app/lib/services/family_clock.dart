import 'package:timezone/timezone.dart' as tz;

import '../models/family_settings.dart';

const weekdayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/// Converts between instants and what a clock on the wall shows in one zone.
class FamilyClock {
  FamilyClock(String zoneName) : _zone = _locationOrUtc(zoneName);

  final tz.Location _zone;

  static tz.Location _locationOrUtc(String name) {
    try {
      return tz.getLocation(name);
    } on tz.LocationNotFoundException {
      return tz.UTC;
    }
  }

  DateTime wall(DateTime instant) => tz.TZDateTime.from(instant, _zone);

  CalendarDay dayOf(DateTime instant) {
    final local = wall(instant);
    return CalendarDay(local.year, local.month, local.day);
  }

  CalendarDay get today => dayOf(DateTime.now());

  DateTime instantAt(CalendarDay day, {int hour = 0, int minute = 0}) =>
      tz.TZDateTime(_zone, day.year, day.month, day.day, hour, minute).toUtc();

  String time(DateTime instant) {
    final local = wall(instant);
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$hour:${local.minute.toString().padLeft(2, '0')} '
        '${local.hour >= 12 ? 'PM' : 'AM'}';
  }

  String dateTime(DateTime instant) =>
      '${shortDay(dayOf(instant))}, ${time(instant)}';

  static String shortDay(CalendarDay day) =>
      '${weekdayNames[day.weekdayFromSunday]} ${day.month}/${day.day}';

  static String longDay(CalendarDay day) => '${shortDay(day)}/${day.year}';
}

String hourLabel(int hour) =>
    '${hour % 12 == 0 ? 12 : hour % 12}${hour >= 12 ? 'pm' : 'am'}';

String hoursAndMinutes(Duration duration) =>
    '${duration.inHours}h ${duration.inMinutes % 60}m';

String elapsed(Duration duration) {
  final minutes = duration.inMinutes % 60;
  final seconds = duration.inSeconds % 60;
  if (duration.inHours > 0) {
    return '${duration.inHours}h ${minutes}m ${seconds}s';
  }
  if (duration.inMinutes > 0) return '${minutes}m ${seconds}s';
  return '${duration.isNegative ? 0 : seconds}s';
}
