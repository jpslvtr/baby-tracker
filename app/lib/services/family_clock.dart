import 'package:timezone/timezone.dart' as tz;

import '../models/family_settings.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Such as "EST - New York".
String zoneLabel(String name) =>
    '${zoneAbbreviation(name)} - ${name.split('/').last.replaceAll('_', ' ')}';

String zoneAbbreviation(String name) =>
    FamilyClock._locationOrUtc(name).currentTimeZone.abbreviation;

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

  /// Today and the three days before, with one more on either side for the
  /// nights that touch them.
  ({DateTime from, DateTime to}) get recentDays =>
      (from: instantAt(today.addDays(-4)), to: instantAt(today.addDays(2)));

  DateTime instantAt(CalendarDay day, {int hour = 0, int minute = 0}) =>
      tz.TZDateTime(_zone, day.year, day.month, day.day, hour, minute).toUtc();

  String time(DateTime instant) {
    final local = wall(instant);
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$hour:${local.minute.toString().padLeft(2, '0')} '
        '${local.hour >= 12 ? 'PM' : 'AM'}';
  }

  /// Such as "12/24/2026 9:05 AM".
  String dateTime(DateTime instant) =>
      '${numericDay(dayOf(instant))} ${time(instant)}';

  /// Such as "December 24, 2026 at 9:05 AM", for form fields.
  String fieldTime(DateTime instant) =>
      '${fieldDay(dayOf(instant))} at ${time(instant)}';

  static String fieldDay(CalendarDay day) =>
      '${_months[day.month - 1]} ${day.day}, ${day.year}';

  static String numericDay(CalendarDay day) =>
      '${monthAndDay(day)}/${day.year}';

  static String monthAndDay(CalendarDay day) =>
      '${'${day.month}'.padLeft(2, '0')}/${'${day.day}'.padLeft(2, '0')}';

  static String longDay(CalendarDay day) =>
      '${day.weekday.label}, ${numericDay(day)}';

  static String weekday(CalendarDay day) => day.weekday.label.substring(0, 3);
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
