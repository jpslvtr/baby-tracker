import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import 'tracked.dart';

/// Keeps the Home Screen and Lock Screen widgets showing what the app shows.
class HomeWidgets {
  HomeWidgets(this._state, {required this.usesEmulator}) {
    _state.addListener(_follow);
    _follow();
    // The times are current until this moment, so a widget added right after
    // leaving the app can show them without checking for newer ones.
    AppLifecycleListener(onHide: () => _show?.call());
  }

  static const _channel = MethodChannel('babytracker/widgets');

  final AppState _state;
  final bool usesEmulator;
  final _subscriptions = <StreamSubscription<void>>[];
  Stage? _stage;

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

  void _stop() {
    _show = null;
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }

  void _watch(Ready ready) {
    final Ready(:family, :settings, :clock) = ready;
    final offered = Tracked.offeredFor(settings);
    final sources = {for (final item in offered) ?item.source};
    final latest = <String, List<Entry>>{};
    final tracksVitaminD = offered.contains(Tracked.vitaminD);
    Set<CalendarDay>? vitaminDDays = tracksVitaminD ? null : const {};

    void show() => _send(
      'show',
      jsonEncode({
        'familyPath': family.id == null ? '' : 'families/${family.id}',
        'timeZone': _state.displayZone ?? settings.timeZone,
        'dayStartHour': settings.dayStartHour,
        'usesEmulator': usesEmulator,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'offered': [for (final item in offered) item.name],
        'times': {
          for (final item in offered)
            item.name: ?item
                .latestIn(latest[item.source?.type] ?? const [])
                ?.millisecondsSinceEpoch,
        },
        'sleeps': [
          for (final entry in latest['Sleep'] ?? const <Entry>[])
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
      if (latest.length < sources.length || vitaminDDays == null) return;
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

    for (final source in sources) {
      listen(
        _state.store.watchLatest(family, source.type, source.count),
        (entries) => latest[source.type] = entries,
      );
    }
    if (tracksVitaminD) {
      // Reaches past today, in case the app stays open overnight.
      listen(
        _state.store.watchVitaminD(
          family,
          clock.today,
          clock.today.addDays(30),
        ),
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
