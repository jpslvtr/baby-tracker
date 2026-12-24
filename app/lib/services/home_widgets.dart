import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import 'tracked.dart';

/// Keeps the Home Screen widgets showing what the app shows.
class HomeWidgets {
  HomeWidgets(this._state, {required this.usesEmulator}) {
    _state.addListener(_follow);
    _follow();
  }

  static const _channel = MethodChannel('babytracker/widgets');

  final AppState _state;
  final bool usesEmulator;
  final _subscriptions = <StreamSubscription<void>>[];
  Stage? _stage;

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
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }

  void _watch(Ready ready) {
    final tracked = Tracked.shownFor(ready.settings);
    final times = <Tracked, Latest>{};
    final familyId = ready.family.id;
    for (final item in tracked) {
      _subscriptions.add(
        _state.store
            .watchLatest(ready.family, item.storedType, item.count)
            .listen(
              (entries) {
                times[item] = item.latestIn(entries);
                if (times.length < tracked.length) return;
                _send('show', {
                  'familyPath': familyId == null ? '' : 'families/$familyId',
                  'timeZone': _state.displayZone ?? ready.settings.timeZone,
                  'usesEmulator': usesEmulator,
                  'items': [
                    for (final item in tracked)
                      {
                        'name': item.name,
                        'since': times[item]!.since?.millisecondsSinceEpoch,
                        'isOngoing': times[item]!.isOngoing,
                      },
                  ],
                });
              },
              onError: (Object error) =>
                  debugPrint('Widgets stopped updating: $error'),
            ),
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
