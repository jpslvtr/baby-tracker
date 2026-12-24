import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/family_settings.dart';
import '../services/auth_service.dart';
import '../services/family_clock.dart';
import '../services/family_store.dart';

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
  try {
    await action();
    return true;
  } on SignInCancelled {
    return false;
  } on UserFacingError catch (error) {
    if (context.mounted) showMessage(context, error.message);
    return false;
  } catch (error) {
    debugPrint('$failure $error');
    if (context.mounted) showMessage(context, failure);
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

class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: InkWell(
      onTap: onTap,
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: value != null && onClear != null
              ? IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.clear),
                  onPressed: onClear,
                )
              : const Icon(Icons.expand_more),
        ),
        child: value == null ? null : Text(value!),
      ),
    ),
  );
}

Future<DateTime?> _pick(
  BuildContext context,
  CupertinoDatePickerMode mode,
  DateTime initial,
  DateTime? minimum,
  DateTime maximum,
) {
  var selected = initial;
  return showModalBottomSheet<DateTime>(
    context: context,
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
              data: const CupertinoThemeData(brightness: Brightness.dark),
              child: CupertinoDatePicker(
                mode: mode,
                initialDateTime: initial,
                minimumDate: minimum,
                maximumDate: maximum,
                onDateTimeChanged: (value) => selected = value,
              ),
            ),
          ),
        ],
      ),
    ),
  );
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

/// Opens one of the app's public pages.
class PageLink extends StatelessWidget {
  const PageLink.privacy({super.key})
    : label = 'Privacy policy',
      _page = 'privacy';
  const PageLink.support({super.key}) : label = 'Help', _page = 'support';

  final String label;
  final String _page;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => attempt(
      context,
      () => launchUrl(Uri.https('jpslvtr.com', '/babytracker/$_page.html')),
    ),
    child: Text(label),
  );
}
