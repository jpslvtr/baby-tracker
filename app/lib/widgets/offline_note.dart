import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import 'controls.dart';

/// Says when the entries were last up to date, while the phone is offline and
/// cannot see what others add.
class OfflineNote extends StatefulWidget {
  const OfflineNote({super.key, required this.ready});

  final Ready ready;

  @override
  State<OfflineNote> createState() => _OfflineNoteState();
}

class _OfflineNoteState extends State<OfflineNote> {
  static const _key = 'lastCurrentAt';

  /// Opening the app often starts with stored entries for a moment.
  static const _patience = Duration(seconds: 5);

  /// A connection lost in the background is only noticed after a while.
  static const _noticeTime = Duration(seconds: 30);

  final _prefs = SharedPreferencesAsync();
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<bool> _subscription;
  Timer? _timer;
  DateTime? _currentAt;
  DateTime? _returnedAt;
  bool _isCurrent = false;
  bool _isShown = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTime());
    _subscription = context
        .read<AppState>()
        .store
        .watchIsCurrent(widget.ready.family)
        .listen(_follow, onError: (Object _) {});
    _lifecycle = AppLifecycleListener(
      onHide: () {
        if (_isCurrent) _saveTime();
      },
      onResume: () => _returnedAt = DateTime.now(),
    );
  }

  Future<void> _loadTime() async {
    final saved = await _prefs.getInt(_key);
    if (saved == null || _currentAt != null || !mounted) return;
    setState(() => _currentAt = DateTime.fromMillisecondsSinceEpoch(saved));
  }

  void _saveTime() {
    final now = DateTime.now();
    _currentAt = now;
    unawaited(_prefs.setInt(_key, now.millisecondsSinceEpoch));
  }

  void _follow(bool isCurrent) {
    final returnedAt = _returnedAt;
    final wasLostWhileAway =
        returnedAt != null &&
        DateTime.now().difference(returnedAt) < _noticeTime;
    if (isCurrent || _isCurrent && !wasLostWhileAway) _saveTime();
    _isCurrent = isCurrent;
    _timer?.cancel();
    if (isCurrent) {
      setState(() => _isShown = false);
    } else {
      _timer = Timer(_patience, () => setState(() => _isShown = true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _subscription.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isShown) return const SizedBox.shrink();
    final currentAt = _currentAt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: StatusBox.error(
        currentAt == null
            ? 'Offline'
            : 'Offline. Last updated '
                  '${widget.ready.clock.dateTime(currentAt)}.',
      ),
    );
  }
}
