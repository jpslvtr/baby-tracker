import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/family_clock.dart';
import '../services/zone_search.dart';
import '../theme.dart';
import 'controls.dart';

/// Slides up the [selected] time zone and a search for others.
Future<String?> pickZone(BuildContext context, {required String? selected}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    sheetAnimationStyle: quickSheet,
    showDragHandle: true,
    builder: (_) => _ZoneSheet(selected: selected),
  );
}

class _ZoneSheet extends StatefulWidget {
  const _ZoneSheet({required this.selected});

  final String? selected;

  @override
  State<_ZoneSheet> createState() => _ZoneSheetState();
}

class _ZoneSheetState extends State<_ZoneSheet> {
  late List<String> _zones = [?widget.selected];
  List<Place> _places = const [];

  /// Says why nothing is listed.
  String? _note;
  String _typed = '';
  Timer? _pause;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  void _show(
    List<String> zones, {
    List<Place> places = const [],
    String? note,
  }) => setState(() {
    _zones = zones;
    _places = places;
    _note = zones.isEmpty && places.isEmpty ? note : null;
  });

  Future<void> _search(String text) async {
    _pause?.cancel();
    final typed = _typed = text.trim();
    if (typed.isEmpty) return _show([?widget.selected]);
    final known = knownZones(typed);
    if (!isPlaceSearch(typed)) {
      return _show(known, note: 'No time zones found.');
    }
    // The last places stay until the next arrive, so the list does not flash.
    _show(known, places: _places, note: 'Searching...');
    try {
      final places = await placesLike(typed);
      if (!mounted || typed != _typed) return;
      _show(known, places: places, note: 'No time zones found.');
      // Apple limits these to about 50 a minute, so they wait for a pause.
      _pause = Timer(
        const Duration(milliseconds: 400),
        () => places.forEach(_loadZones),
      );
    } on PlatformException {
      if (!mounted || typed != _typed) return;
      _show(
        onePerName([...known, ...zonesOfBigCities(typed)]),
        note: 'Could not look up that place. Check your connection.',
      );
    }
  }

  Future<void> _loadZones(Place place) async {
    try {
      await zonesOf(place);
      if (mounted) setState(() {});
    } on PlatformException {
      // The place still shows, and tapping it tries again.
    }
  }

  Future<void> _pickPlace(Place place) async {
    _pause?.cancel();
    final typed = _typed;
    var zones = const <String>[];
    var note = 'That place has no time zone.';
    try {
      zones = await zonesOf(place);
    } on PlatformException {
      note = 'Could not look up that place. Please try again.';
    }
    if (!mounted || typed != _typed) return;
    if (zones.length == 1) return Navigator.pop(context, zones.single);
    _show(zones, note: note);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.42,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'City, state, country, zip code or time zone',
                  ),
                  onChanged: _search,
                ),
              ),
              if (_note case final note?)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    note,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.colors.mutedText),
                  ),
                ),
              Expanded(
                child: ListView(
                  children: [
                    for (final zone in _zones)
                      _ResultRow(
                        zoneName(zone),
                        detail: zoneDetail(zone),
                        time: _timeIn(zone),
                        isPicked:
                            selected != null &&
                            zoneName(zone) == zoneName(selected),
                        onTap: () => Navigator.pop(context, zone),
                      ),
                    for (final place in _places) _placeRow(place),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeRow(Place place) {
    final zones = knownZonesOf(place);
    return _ResultRow(
      [place.title, if (place.subtitle.isNotEmpty) place.subtitle].join(', '),
      detail: switch (zones) {
        null => '',
        [] => 'No time zone',
        [final zone] => '${zoneName(zone)}, ${zoneDetail(zone)}',
        _ => '${zones.length} time zones',
      },
      time: switch (zones) {
        [final zone] => _timeIn(zone),
        _ => null,
      },
      onTap: () => _pickPlace(place),
    );
  }

  /// The time there now, with the weekday when it is not the same day here.
  String _timeIn(String zone) {
    final now = DateTime.now();
    final there = FamilyClock(zone);
    final day = there.dayOf(now);
    final isSameDay = day == FamilyClock(widget.selected ?? zone).dayOf(now);
    return '${isSameDay ? '' : '${FamilyClock.weekday(day)} '}${there.time(now)}';
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(
    this.title, {
    required this.detail,
    required this.time,
    this.isPicked = false,
    required this.onTap,
  });

  final String title;
  final String detail;
  final String? time;
  final bool isPicked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 13, color: context.colors.mutedText);
    return Semantics(
      button: true,
      selected: isPicked,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: isPicked ? FontWeight.w600 : null,
                      ),
                    ),
                    Text(detail, overflow: TextOverflow.ellipsis, style: muted),
                  ],
                ),
              ),
              if (time case final time?) Text(time, style: muted),
              if (isPicked) const Icon(Icons.check, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
