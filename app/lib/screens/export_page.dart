import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/entry_filter.dart';
import '../models/family_settings.dart';
import '../services/export.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';

/// Every kind of entry once. The other filters are combinations of these.
const _types = [
  EntryFilter.breastMilk,
  EntryFilter.formula,
  EntryFilter.diapers,
  EntryFilter.pump,
  EntryFilter.sleep,
  EntryFilter.solids,
];

/// Picks which entries to save or send as a file.
class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.ready});

  final Ready ready;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  late CalendarDay _from = widget.ready.settings.birthDate;
  late CalendarDay _to = widget.ready.clock.today;
  late final _offered = [
    for (final type in _types)
      if (type.isOffered(widget.ready.settings)) type,
  ];
  late final _picked = {..._offered};
  late bool _withVitaminD = widget.ready.settings.vitaminD.isVisible;
  String? _problem;
  bool _exporting = false;

  /// With every type picked, old kinds of entries that have no type of their
  /// own here are included too.
  bool _isPicked(Entry entry) =>
      _picked.length == _offered.length ||
      _picked.any((type) => type.matches(entry));

  Future<void> _export() async {
    if (_picked.isEmpty && !_withVitaminD) {
      return setState(() => _problem = 'Please select at least one type');
    }
    setState(() {
      _problem = null;
      _exporting = true;
    });
    final Ready(:family, :clock) = widget.ready;
    final store = context.read<AppState>().store;
    await attempt(context, () async {
      final (entries, vitaminDDays) = await (
        _picked.isEmpty
            ? Future.value(const <Entry>[])
            : store.allBetween(
                family,
                clock.instantAt(_from),
                clock.instantAt(_to.addDays(1)),
              ),
        _withVitaminD
            ? store.allVitaminD(family, _from, _to)
            : Future.value(const <CalendarDay>{}),
      ).wait;
      final picked = entries.where(_isPicked).toList();
      if (!mounted) return;
      if (picked.isEmpty && vitaminDDays.isEmpty) {
        return setState(() => _problem = 'No entries match these filters.');
      }
      final newestFirst = vitaminDDays.toList()..sort((a, b) => b.compareTo(a));
      await shareJson(
        exportJson(picked, newestFirst),
        fileName: 'burp-log-$_from-to-$_to.json',
      );
    }, failure: 'Could not export. Check your connection and try again.');
    if (mounted) setState(() => _exporting = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Export Entries')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Section(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DateRangeFields(
                from: _from,
                to: _to,
                last: widget.ready.clock.today,
                onChanged: (from, to) => setState(() {
                  _from = from;
                  _to = to;
                }),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 18, bottom: 6),
                child: MicroLabel('Select Data to Export'),
              ),
              for (final type in _offered)
                CheckRow(
                  type.label,
                  value: _picked.contains(type),
                  onChanged: (on) => setState(
                    () => on ? _picked.add(type) : _picked.remove(type),
                  ),
                ),
              if (widget.ready.settings.vitaminD.isVisible)
                CheckRow(
                  'Vitamin D',
                  value: _withVitaminD,
                  onChanged: (on) => setState(() => _withVitaminD = on),
                ),
              const SizedBox(height: 18),
              AppButton(
                _exporting ? 'Exporting...' : 'Export JSON',
                tone: ButtonTone.primary,
                onPressed: _exporting ? null : _export,
              ),
              if (_problem case final problem?) StatusBox.error(problem),
            ],
          ),
        ),
      ),
    ),
  );
}
