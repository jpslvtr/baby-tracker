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
  static const _themeModeKey = 'themeMode';
  static const _weekStartKey = 'weekStart';
  static const _familyKey = 'family';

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

  // Preferences change in memory at once and reach the disk later, so the
  // screen does not wait for the futures.
  void setThemeMode(ThemeMode mode) {
    unawaited(_prefs.setString(_themeModeKey, mode.name));
    notifyListeners();
  }

  Weekday get weekStart =>
      Weekday.values.asNameMap()[_prefs.getString(_weekStartKey)] ??
      Weekday.sunday;

  void setWeekStart(Weekday day) {
    unawaited(_prefs.setString(_weekStartKey, day.name));
    notifyListeners();
  }

  /// The zone this phone shows times in, or null to use the family's.
  String? get displayZone => _prefs.getString(_zoneKey);

  void setDisplayZone(String? zone) {
    if (zone == null) {
      unawaited(_prefs.remove(_zoneKey));
    } else {
      unawaited(_prefs.setString(_zoneKey, zone));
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
    final remembered = _rememberedFamily(user);
    remembered == null
        ? await _findFamily(user)
        : _open(user, remembered, isRemembered: true);
  }

  /// The family this person last opened here, so that starting the app does not
  /// wait for the server.
  Family? _rememberedFamily(User user) =>
      switch (_prefs.getStringList(_familyKey)) {
        [final uid, final path] when uid == user.uid => store.familyAt(path),
        _ => null,
      };

  Future<void> _findFamily(User user) async {
    final session = _session;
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

  void open(User user, Family family) =>
      _open(user, family, isRemembered: false);

  void _open(User user, Family family, {required bool isRemembered}) {
    final session = ++_session;
    unawaited(_prefs.setStringList(_familyKey, [user.uid, family.path]));
    _settingsSubscription?.cancel();
    // Without saved settings, a connection that never answers would leave the
    // app loading forever.
    unawaited(
      Future<void>.delayed(answerLimit, () {
        if (session == _session && _stage is Loading) {
          _show(const LoadFailed());
        }
      }),
    );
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
            if (session != _session) return;
            // They may have left this family on another phone.
            isRemembered ? _findFamily(user) : _show(const LoadFailed());
          },
        );
  }

  Future<void> deleteAccount(User user, Family? family) async {
    var hasLeft = false;
    try {
      await auth.deleteAccount(
        user,
        deleteData: () async {
          if (family == null) return;
          await _leave(user, family);
          hasLeft = true;
        },
      );
    } catch (_) {
      // The account is still there, so show where it can be tried again.
      if (hasLeft) retry();
      rethrow;
    }
  }

  Future<void> leaveFamily(User user, Family family) async {
    await _leave(user, family);
    _show(NeedsFamily(user));
  }

  Future<void> _leave(User user, Family family) async {
    // Stop listening first: access ends as soon as the person leaves.
    _session++;
    await _settingsSubscription?.cancel();
    unawaited(_prefs.remove(_familyKey));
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
