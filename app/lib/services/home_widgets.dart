import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import 'family_clock.dart';
import 'tracked.dart';

/// Keeps the Home Screen and Lock Screen widgets showing what the app shows.
class HomeWidgets {
  HomeWidgets(this._state, {required this.usesEmulator}) {
    _state.addListener(_follow);
    _follow();
    // The times are current until this moment, so a widget added right after
    // leaving the app can show them without checking for newer ones.
    AppLifecycleListener(onHide: () => _show?.call(), onResume: _followDay);
  }

  static const _channel = MethodChannel('burplog/widgets');

  final AppState _state;
  final bool usesEmulator;
  final _subscriptions = <StreamSubscription<void>>[];
  Stage? _stage;
  CalendarDay? _day;

  /// Sends the latest times. Null until they have all arrived.
  VoidCallback? _show;

  void _follow() {
    final stage = _state.stage;
    if (identical(stage, _stage)) return;
    _stage = stage;
    switch (stage) {
      case Ready():
        _stop();
        _watch(stage);
      case SignedOut() || NeedsFamily() || NeedsSettings():
        _stop();
        _send('clear');
      // The last known times still hold while the app loads.
      case Loading() || LoadFailed():
        _stop();
    }
  }

  /// The recent days move on while the app is away.
  void _followDay() {
    final stage = _stage;
    if (stage is! Ready || stage.clock.today == _day) return;
    _stop();
    _watch(stage);
  }

  void _stop() {
    _show = null;
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }

  void _watch(Ready ready) {
    final Ready(:family, :settings, :clock) = ready;
    _day = clock.today;
    final offered = Tracked.offeredFor(settings);
    final timed = offered.where((item) => item.source != null);
    List<Entry>? recent;
    // Looked up only for what the recent days do not have.
    final older = <String, List<Entry>?>{};
    final searched = <String, int>{};
    List<Entry> entriesFor(Tracked item) {
      final found = [...?recent].where(item.matches).toList();
      return found.isEmpty ? [...?older[item.source?.type]] : found;
    }

    final tracksVitaminD = offered.contains(Tracked.vitaminD);
    Set<CalendarDay>? vitaminDDays = tracksVitaminD ? null : const {};

    void show() => _send(
      'show',
      jsonEncode({
        'familyPath': family.path,
        'timeZone': _state.displayZone ?? settings.timeZone,
        'familyTimeZone': settings.timeZone,
        'dayStartHour': settings.dayStartHour,
        'usesEmulator': usesEmulator,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'offered': [for (final item in offered) item.name],
        'times': {
          for (final item in offered)
            item.name: ?item.latestIn(entriesFor(item))?.millisecondsSinceEpoch,
        },
        'sleeps': [
          for (final entry in entriesFor(Tracked.sleep))
            if (entry is SleepEntry)
              {
                'start': entry.start.millisecondsSinceEpoch,
                'end': entry.end?.millisecondsSinceEpoch,
              },
        ],
        'vitaminDDays': [for (final day in vitaminDDays!) '$day'],
      }),
    );

    void showWhenComplete() {
      if (recent == null || older.containsValue(null) || vitaminDDays == null) {
        return;
      }
      _show = show;
      show();
    }

    void listen<T>(Stream<T> stream, void Function(T) onData) =>
        _subscriptions.add(
          stream.listen(
            (data) {
              onData(data);
              showWhenComplete();
            },
            onError: (Object error) =>
                debugPrint('Widgets stopped updating: $error'),
          ),
        );

    // Goes further back each time until everything of this type is found.
    void lookBack(String type, int count) {
      older[type] = null;
      searched[type] = count;
      listen(_state.store.watchLatest(family, type, count), (entries) {
        if (searched[type] != count) return;
        final isMissing = timed.any(
          (item) =>
              item.source!.type == type &&
              !entries.any(item.matches) &&
              ![...?recent].any(item.matches),
        );
        isMissing && entries.length == count
            ? lookBack(type, count * 5)
            : older[type] = entries;
      });
    }

    listen(_state.store.watchRecent(family, clock), (entries) {
      recent = entries;
      for (final item in timed) {
        final (:type, :count) = item.source!;
        if (older.containsKey(type) || entries.any(item.matches)) continue;
        lookBack(type, count);
      }
    });
    if (tracksVitaminD) {
      // Reaches past today, in case the app stays open overnight.
      final today = FamilyClock(settings.timeZone).today;
      listen(
        _state.store.watchVitaminD(family, today, today.addDays(30)),
        (days) => vitaminDDays = days,
      );
    }
  }

  /// The app works the same without widgets, so a failure is only logged.
  Future<void> _send(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } catch (error) {
      debugPrint('Could not update the widgets: $error');
    }
  }
}
