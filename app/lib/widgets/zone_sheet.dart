import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  late List<String> _shown = [?widget.selected];

  /// Says why nothing is listed.
  String? _note;
  String _typed = '';
  Timer? _pause;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  void _search(String text) {
    _pause?.cancel();
    _typed = text.trim();
    if (_typed.isEmpty) {
      return setState(() {
        _shown = [?widget.selected];
        _note = null;
      });
    }
    final known = knownZones(_typed);
    setState(() {
      _shown = known;
      _note = known.isEmpty ? 'Searching...' : null;
    });
    if (isPlaceSearch(_typed)) {
      // Apple limits how often a phone can look up places.
      _pause = Timer(
        const Duration(milliseconds: 350),
        () => _addPlace(_typed, known),
      );
    } else if (known.isEmpty) {
      setState(() => _note = 'No time zones found.');
    }
  }

  Future<void> _addPlace(String typed, List<String> known) async {
    var ofPlace = const <String>[];
    var note = 'No time zones found.';
    try {
      ofPlace = await zonesOfPlace(typed);
    } on PlatformException {
      note = 'Could not look up that place. Check your connection.';
    }
    if (!mounted || typed != _typed) return;
    setState(() {
      // Below what is already listed, so nothing moves under a finger.
      _shown = onePerName([...known, ...ofPlace]);
      _note = _shown.isEmpty ? note : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.35,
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
                child: ListView.builder(
                  itemExtent: optionHeight,
                  itemCount: _shown.length,
                  itemBuilder: (context, index) {
                    final zone = _shown[index];
                    return OptionRow(
                      zoneName(zone),
                      detail: zoneOffset(zone),
                      isPicked:
                          selected != null &&
                          zoneName(zone) == zoneName(selected),
                      onTap: () => Navigator.pop(context, zone),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
