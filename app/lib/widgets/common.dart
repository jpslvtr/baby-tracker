import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/family_settings.dart';
import '../services/auth_service.dart';
import '../services/family_clock.dart';
import '../services/family_store.dart';
import 'controls.dart';

void showMessage(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

/// Shows why [action] failed. Returns whether it worked.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() action, {
  String failure = 'Something went wrong. Please try again.',
}) async {
  // The screen that started this may be gone by the time it fails.
  final messenger = ScaffoldMessenger.of(context);
  void show(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  try {
    await action();
    return true;
  } on SignInCancelled {
    return false;
  } on UserFacingError catch (error) {
    show(error.message);
    return false;
  } catch (error) {
    debugPrint('$failure $error');
    show(failure);
    return false;
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(
            action,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Subscribes once per [query] value, and again when it changes.
class LiveQuery<T> extends StatefulWidget {
  const LiveQuery({
    super.key,
    required this.query,
    required this.watch,
    required this.builder,
  });

  final Object query;
  final Stream<T> Function() watch;

  /// Data is null until the first result arrives.
  final Widget Function(BuildContext context, T? data) builder;

  @override
  State<LiveQuery<T>> createState() => _LiveQueryState<T>();
}

class _LiveQueryState<T> extends State<LiveQuery<T>> {
  late Stream<T> _stream = widget.watch();

  @override
  void didUpdateWidget(LiveQuery<T> old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _stream = widget.watch();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        debugPrint('Query failed: ${snapshot.error}');
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Could not load this. Check your connection.'),
        );
      }
      return widget.builder(
        context,
        snapshot.connectionState == ConnectionState.waiting
            ? null
            : snapshot.data,
      );
    },
  );
}

Future<DateTime?> _pick(
  BuildContext context,
  CupertinoDatePickerMode mode,
  DateTime initial,
  DateTime? minimum,
  DateTime maximum,
) async {
  var selected = initial;
  var hasMoved = false;
  final picked = await showModalBottomSheet<DateTime>(
    context: context,
    sheetAnimationStyle: quickSheet,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Done'),
            ),
          ),
          SizedBox(
            height: 220,
            child: CupertinoTheme(
              data: CupertinoThemeData(
                brightness: Theme.of(context).brightness,
              ),
              child: Localizations.override(
                context: context,
                // Nothing after today can be picked.
                delegates: [_DayNamesDelegate(maximum)],
                child: CupertinoDatePicker(
                  mode: mode,
                  initialDateTime: initial,
                  minimumDate: minimum,
                  maximumDate: maximum,
                  onDateTimeChanged: (value) {
                    selected = value;
                    hasMoved = true;
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  // Tapping outside keeps a change, as in other lists that close by a tap.
  return picked ?? (hasMoved ? selected : null);
}

/// Picks a past moment, shown and read in the family's time zone.
Future<DateTime?> pickPastTime(
  BuildContext context,
  FamilyClock clock,
  DateTime? current,
) async {
  DateTime fields(DateTime instant) {
    final wall = clock.wall(instant);
    return DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute);
  }

  final now = fields(DateTime.now());
  final initial = current == null ? now : fields(current);
  final picked = await _pick(
    context,
    CupertinoDatePickerMode.dateAndTime,
    initial.isAfter(now) ? now : initial,
    null,
    now,
  );
  if (picked == null) return null;
  return clock.instantAt(
    CalendarDay(picked.year, picked.month, picked.day),
    hour: picked.hour,
    minute: picked.minute,
  );
}

Future<CalendarDay?> pickDay(
  BuildContext context, {
  required CalendarDay initial,
  CalendarDay? first,
  required CalendarDay last,
}) async {
  DateTime fields(CalendarDay day) => DateTime(day.year, day.month, day.day);
  final start = last < initial
      ? last
      : first != null && initial < first
      ? first
      : initial;
  final picked = await _pick(
    context,
    CupertinoDatePickerMode.date,
    fields(start),
    first == null ? null : fields(first),
    fields(last),
  );
  return picked == null
      ? null
      : CalendarDay(picked.year, picked.month, picked.day);
}

/// The first and last day of a range, which always stay in order.
class DateRangeFields extends StatelessWidget {
  const DateRangeFields({
    super.key,
    required this.from,
    required this.to,
    required this.last,
    required this.onChanged,
  });

  final CalendarDay from;
  final CalendarDay to;

  /// The latest day that can be picked.
  final CalendarDay last;
  final void Function(CalendarDay from, CalendarDay to) onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PickerField(
        label: 'Start Date',
        value: FamilyClock.fieldDay(from),
        onTap: () async {
          final day = await pickDay(context, initial: from, last: last);
          if (day != null) onChanged(day, to < day ? day : to);
        },
      ),
      PickerField(
        label: 'End Date',
        value: FamilyClock.fieldDay(to),
        onTap: () async {
          final day = await pickDay(
            context,
            initial: to,
            first: from,
            last: last,
          );
          if (day != null) onChanged(from, day);
        },
      ),
    ],
  );
}

/// Names today in the family's zone, which the phone may not share.
class _DayNames extends DefaultCupertinoLocalizations {
  const _DayNames(this.today);

  final DateTime today;

  @override
  String datePickerMediumDate(DateTime date) => DateUtils.isSameDay(date, today)
      ? super.todayLabel
      : super.datePickerMediumDate(date);

  @override
  String get todayLabel => datePickerMediumDate(DateTime.now());
}

class _DayNamesDelegate extends LocalizationsDelegate<CupertinoLocalizations> {
  const _DayNamesDelegate(this.today);

  final DateTime today;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      SynchronousFuture(_DayNames(today));

  @override
  bool shouldReload(_DayNamesDelegate old) => old.today != today;
}

/// Rebuilds every second, for running timers.
class EverySecond extends StatelessWidget {
  EverySecond({super.key, required this.builder});

  final Widget Function(BuildContext context, DateTime now) builder;
  final _ticks = Stream<void>.periodic(const Duration(seconds: 1));

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: _ticks,
    builder: (context, _) => builder(context, DateTime.now()),
  );
}

/// Opens one of the app's public pages, such as "privacy".
Future<void> openPage(BuildContext context, String page) => attempt(
  context,
  () => launchUrl(Uri.https('jpslvtr.com', '/burplog/$page.html')),
);
