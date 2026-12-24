import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import 'common.dart';

enum EntryKind {
  diaper('Diaper'),
  breastMilk('Bottle - Breast Milk'),
  formula('Bottle - Formula'),
  pump('Pump'),
  solids('Solids'),
  sleep('Sleep'),
  breastFeed('Breast Feed');

  const EntryKind(this.label);
  final String label;

  bool get hasVolume => this == breastMilk || this == formula || this == pump;

  static List<EntryKind> addable(FamilySettings settings) => [
    diaper,
    if (settings.breastMilk.isAddable) breastMilk,
    if (settings.formula.isAddable) formula,
    if (settings.pumping.isAddable) pump,
    if (settings.solids.isAddable) solids,
    if (settings.sleep.isAddable) sleep,
  ];

  static EntryKind of(Entry entry) => switch (entry) {
    BottleEntry(kind: MilkKind.formula) => formula,
    BottleEntry() => breastMilk,
    BreastFeedEntry() => breastFeed,
    DiaperEntry() => diaper,
    PumpEntry() => pump,
    SolidsEntry() => solids,
    SleepEntry() => sleep,
  };
}

const _otherBrand = 'Other';

/// Adds an entry of [kind], or edits [existing].
class EntryForm extends StatefulWidget {
  const EntryForm({
    super.key,
    required this.ready,
    required this.kind,
    this.existing,
    required this.onSubmit,
  });

  final Ready ready;
  final EntryKind kind;
  final Entry? existing;
  final void Function(Entry entry) onSubmit;

  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  FamilySettings get _settings => widget.ready.settings;

  late DateTime _start = widget.existing?.start ?? DateTime.now();
  late DateTime? _end = switch (widget.existing) {
    SleepEntry(:final end) => end,
    _ => null,
  };
  late DiaperKind _diaper = switch (widget.existing) {
    DiaperEntry(:final kind) => kind,
    _ => DiaperKind.pee,
  };
  late VolumeUnit _unit = _existingVolume?.unit ?? _settings.unit;
  late final _amount = TextEditingController(
    text: _existingVolume == null ? '' : _plain(_existingVolume!.amount),
  );
  late String _brand = _initialBrand();
  late final _notes = TextEditingController(text: _notesWithoutBrand());

  Volume? get _existingVolume => switch (widget.existing) {
    BottleEntry(:final volume) || PumpEntry(:final volume) => volume,
    _ => null,
  };

  static String _plain(double amount) =>
      amount.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  bool _isBrand(String text) =>
      _settings.brands.contains(text) || _settings.pastBrands.contains(text);

  String get _firstNoteLine => (widget.existing?.notes ?? '').split('\n').first;

  String _initialBrand() {
    final existing = widget.existing;
    if (existing is BottleEntry) {
      // Older bottles only name the brand in the first line of the notes.
      return existing.brand ??
          (_isBrand(_firstNoteLine) ? _firstNoteLine : _otherBrand);
    }
    return _settings.brands.firstOrNull ?? _otherBrand;
  }

  /// Older bottles without a brand field stay that way, so the website can
  /// still read a brand from their notes that this app does not know.
  String? get _brandToStore {
    final existing = widget.existing;
    final hadNoBrand = existing is BottleEntry && existing.brand == null;
    return hadNoBrand && _brand == _otherBrand ? null : _brand;
  }

  String _notesWithoutBrand() {
    final notes = widget.existing?.notes ?? '';
    if (widget.kind != EntryKind.formula ||
        !(_isBrand(_firstNoteLine) || _firstNoteLine == _brand)) {
      return notes;
    }
    return notes.split('\n').skip(1).join('\n');
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  double? get _typedAmount =>
      double.tryParse(_amount.text.trim().replaceAll(',', '.'));

  void _changeUnit(VolumeUnit unit) {
    final amount = _typedAmount;
    setState(() {
      if (amount != null) {
        _amount.text = _plain(Volume(amount, _unit).convertedTo(unit).amount);
      }
      _unit = unit;
    });
  }

  void _submit() {
    final now = DateTime.now();
    final end = _end;
    final amount = _typedAmount;
    final problem = _start.isAfter(now)
        ? 'The start time cannot be in the future.'
        : widget.kind.hasVolume &&
              (amount == null || !amount.isFinite || amount <= 0)
        ? 'Enter an amount greater than 0.'
        : end != null && end.isAfter(now)
        ? 'The end time cannot be in the future.'
        : end != null && !end.isAfter(_start)
        ? 'The end time must be after the start time.'
        : null;
    if (problem != null) return showMessage(context, problem);

    final id = widget.existing?.id ?? '';
    final notes = _notes.text.trim();
    // The website reads the brand from the first line of the notes.
    final brandNotes = _brand == _otherBrand ? notes : '$_brand\n$notes';
    widget.onSubmit(switch (widget.kind) {
      EntryKind.diaper => DiaperEntry(
        id: id,
        start: _start,
        notes: notes,
        kind: _diaper,
      ),
      EntryKind.breastMilk => BottleEntry(
        id: id,
        start: _start,
        notes: notes,
        kind: MilkKind.breastMilk,
        volume: Volume(amount!, _unit),
      ),
      EntryKind.formula => BottleEntry(
        id: id,
        start: _start,
        notes: brandNotes,
        kind: MilkKind.formula,
        volume: Volume(amount!, _unit),
        brand: _brandToStore,
      ),
      EntryKind.pump => PumpEntry(
        id: id,
        start: _start,
        notes: notes,
        volume: Volume(amount!, _unit),
      ),
      EntryKind.solids => SolidsEntry(id: id, start: _start, notes: notes),
      EntryKind.sleep => SleepEntry(
        id: id,
        start: _start,
        notes: notes,
        end: end,
      ),
      EntryKind.breastFeed => BreastFeedEntry(
        id: id,
        start: _start,
        notes: notes,
      ),
    });
  }

  @override
  Widget build(BuildContext context) {
    final clock = widget.ready.clock;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickerField(
          label: 'Start time',
          value: clock.dateTime(_start),
          onTap: () async {
            final time = await pickPastTime(context, clock, _start);
            if (time != null) setState(() => _start = time);
          },
        ),
        if (widget.kind == EntryKind.sleep)
          PickerField(
            label: 'End time (blank while asleep)',
            value: _end == null ? null : clock.dateTime(_end!),
            onTap: () async {
              final time = await pickPastTime(context, clock, _end);
              if (time != null) setState(() => _end = time);
            },
            onClear: () => setState(() => _end = null),
          ),
        if (widget.kind == EntryKind.diaper)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: SegmentedButton<DiaperKind>(
              segments: [
                for (final kind in DiaperKind.values)
                  ButtonSegment(value: kind, label: Text(kind.stored)),
              ],
              selected: {_diaper},
              onSelectionChanged: (picked) =>
                  setState(() => _diaper = picked.first),
            ),
          ),
        if (widget.kind.hasVolume)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Amount'),
                  ),
                ),
                const SizedBox(width: 12),
                SegmentedButton<VolumeUnit>(
                  showSelectedIcon: false,
                  segments: [
                    for (final unit in VolumeUnit.values)
                      ButtonSegment(value: unit, label: Text(unit.name)),
                  ],
                  selected: {_unit},
                  onSelectionChanged: (picked) => _changeUnit(picked.first),
                ),
              ],
            ),
          ),
        if (widget.kind == EntryKind.formula)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: DropdownButtonFormField<String>(
              initialValue: _brand,
              decoration: const InputDecoration(labelText: 'Brand'),
              items: [
                for (final brand in {..._settings.brands, _brand, _otherBrand})
                  DropdownMenuItem(value: brand, child: Text(brand)),
              ],
              onChanged: (brand) => setState(() => _brand = brand!),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
          ),
        ),
        const SizedBox(height: 6),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.existing == null ? 'Add entry' : 'Save'),
        ),
      ],
    );
  }
}
