import 'package:flutter/material.dart';

import '../services/family_clock.dart';
import '../services/places.dart';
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
  List<Place> _found = const [];
  Places? _places;
  String _typed = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _places = await Places.onThisPhone;
    if (mounted) _search(_typed);
  }

  void _search(String text) => setState(() {
    _typed = text.trim();
    _zones = _typed.isEmpty ? [?widget.selected] : knownZones(_typed);
    _found = _places?.find(_typed) ?? const [];
  });

  void _pickPlace(List<String> zones) {
    if (zones.length == 1) return Navigator.pop(context, zones.single);
    setState(() {
      _zones = zones;
      _found = const [];
    });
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
              if (_places != null && _zones.isEmpty && _found.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'No time zones found.',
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
                    for (final place in _found) _placeRow(place),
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
    final zones = onePerName(place.zones);
    return switch (zones) {
      [final zone] => _ResultRow(
        place.label,
        detail: '${zoneName(zone)}, ${zoneDetail(zone)}',
        time: _timeIn(zone),
        onTap: () => _pickPlace(zones),
      ),
      _ => _ResultRow(
        place.label,
        detail: '${zones.length} time zones',
        onTap: () => _pickPlace(zones),
      ),
    };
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
    this.time,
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
