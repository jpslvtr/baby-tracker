import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/family_settings.dart';
import 'services/auth_service.dart';
import 'services/family_clock.dart';
import 'services/family_store.dart';

sealed class Stage {
  const Stage();
}

class Loading extends Stage {
  const Loading();
}

class LoadFailed extends Stage {
  const LoadFailed();
}

class SignedOut extends Stage {
  const SignedOut();
}

class NeedsFamily extends Stage {
  const NeedsFamily(this.user);
  final User user;
}

class NeedsSettings extends Stage {
  const NeedsSettings(this.user, this.family);
  final User user;
  final Family family;
}

class Ready extends Stage {
  const Ready(this.user, this.family, this.settings, this.clock);
  final User user;
  final Family family;
  final FamilySettings settings;
  final FamilyClock clock;
}

class AppState extends ChangeNotifier {
  AppState(this.auth, this.store, this._prefs) {
    _userSubscription = auth.userChanges.listen(_onUser);
  }

  static const _zoneKey = 'displayTimeZone';
  static const _otherZoneKey = 'otherTimeZone';
  static const _themeModeKey = 'themeMode';

  final AuthService auth;
  final FamilyStore store;
  final SharedPreferences _prefs;
  late final StreamSubscription<User?> _userSubscription;
  StreamSubscription<FamilySettings?>? _settingsSubscription;
  User? _user;

  /// Changes whenever the signed-in person or family does, so slow answers for
  /// an earlier one can be ignored.
  int _session = 0;

  Stage _stage = const Loading();
  Stage get stage => _stage;

  void _show(Stage stage) {
    _stage = stage;
    notifyListeners();
  }

  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_prefs.getString(_themeModeKey)] ??
      ThemeMode.system;

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString(_themeModeKey, mode.name);
    notifyListeners();
  }

  /// The zone this phone shows times in, or null to use the family's.
  String? get displayZone => _prefs.getString(_zoneKey);

  /// The last zone picked besides the family's, kept so that switching back to
  /// it is quick.
  String? get otherZone => _prefs.getString(_otherZoneKey) ?? displayZone;

  Future<void> setDisplayZone(String? zone) async {
    if (zone == null) {
      await _prefs.remove(_zoneKey);
    } else {
      await _prefs.setString(_zoneKey, zone);
      await _prefs.setString(_otherZoneKey, zone);
    }
    final current = _stage;
    if (current is Ready) {
      _show(_ready(current.user, current.family, current.settings));
    }
  }

  Ready _ready(User user, Family family, FamilySettings settings) => Ready(
    user,
    family,
    settings,
    FamilyClock(displayZone ?? settings.timeZone),
  );

  Future<void> _onUser(User? user) async {
    _user = user;
    final session = ++_session;
    await _settingsSubscription?.cancel();
    _settingsSubscription = null;
    if (session != _session) return;
    if (user == null) return _show(const SignedOut());

    _show(const Loading());
    try {
      final family = await store.familyOf(user);
      if (session != _session) return;
      family == null ? _show(NeedsFamily(user)) : open(user, family);
    } catch (error) {
      debugPrint('Could not load the family: $error');
      if (session == _session) _show(const LoadFailed());
    }
  }

  void retry() => _onUser(_user);

  void open(User user, Family family) {
    final session = ++_session;
    _settingsSubscription?.cancel();
    _settingsSubscription = store
        .watchSettings(family)
        .listen(
          (settings) {
            if (session != _session) return;
            _show(
              settings == null
                  ? NeedsSettings(user, family)
                  : _ready(user, family, settings),
            );
          },
          onError: (Object error) {
            debugPrint('Settings stopped updating: $error');
            if (session == _session) _show(const LoadFailed());
          },
        );
  }

  Future<void> deleteAccount(User user, Family? family, {String? password}) =>
      auth.deleteAccount(
        user,
        password: password,
        deleteData: () async {
          if (family != null) await _leave(user, family);
        },
      );

  Future<void> leaveFamily(User user, Family family) async {
    await _leave(user, family);
    _show(NeedsFamily(user));
  }

  Future<void> _leave(User user, Family family) async {
    // Stop listening first: access ends as soon as the person leaves.
    _session++;
    await _settingsSubscription?.cancel();
    _show(const Loading());
    try {
      await store.leaveFamily(user, family);
    } catch (_) {
      retry();
      rethrow;
    }
  }

  @override
  void dispose() {
    _userSubscription.cancel();
    _settingsSubscription?.cancel();
    super.dispose();
  }
}
