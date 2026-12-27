import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../theme.dart';
import 'common.dart';
import 'controls.dart';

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
    if (settings.diapers.isAddable) diaper,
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
    this.onCancel,
    required this.onSubmit,
  });

  final Ready ready;
  final EntryKind kind;
  final Entry? existing;
  final VoidCallback? onCancel;
  final void Function(Entry entry) onSubmit;

  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  FamilySettings get _settings => widget.ready.settings;

  /// A new sleep starts blank, so a guess is never logged by accident.
  late DateTime? _start =
      widget.existing?.start ??
      (widget.kind == EntryKind.sleep ? null : DateTime.now());

  /// Editing a sleep in progress offers now as its end.
  late DateTime? _end = switch (widget.existing) {
    SleepEntry(:final end) => end ?? DateTime.now(),
    _ => null,
  };
  String? _problem;
  late DiaperKind _diaper = switch (widget.existing) {
    DiaperEntry(:final kind) => kind,
    _ => DiaperKind.pee,
  };
  late VolumeUnit _unit = _existingVolume?.unit ?? _settings.unit;
  late final _amount = TextEditingController(
    text: _existingVolume?.amount.toStringAsFixed(2),
  );
  late String _brand = _initialBrand();
  late final _notes = TextEditingController(text: _notesWithoutBrand());

  Volume? get _existingVolume => switch (widget.existing) {
    BottleEntry(:final volume) || PumpEntry(:final volume) => volume,
    _ => null,
  };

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
        _amount.text = Volume(
          amount,
          _unit,
        ).convertedTo(unit).amount.toStringAsFixed(2);
      }
      _unit = unit;
    });
  }

  void _submit() {
    final now = DateTime.now();
    final start = _start;
    final end = _end;
    final amount = _typedAmount;
    final problem = start == null
        ? 'Start time is required'
        : start.isAfter(now)
        ? 'Start time cannot be in the future'
        : widget.kind.hasVolume &&
              (amount == null || !amount.isFinite || amount <= 0)
        ? 'Amount must be greater than 0'
        : end != null && end.isAfter(now)
        ? 'End time cannot be in the future'
        : end != null && !end.isAfter(start)
        ? 'End time must be after start time'
        : null;
    setState(() => _problem = problem);
    if (start == null || problem != null) return;

    final id = widget.existing?.id ?? '';
    final notes = _notes.text.trim();
    // The website reads the brand from the first line of the notes.
    final brandNotes = _brand == _otherBrand ? notes : '$_brand\n$notes';
    widget.onSubmit(switch (widget.kind) {
      EntryKind.diaper => DiaperEntry(
        id: id,
        start: start,
        notes: notes,
        kind: _diaper,
      ),
      EntryKind.breastMilk => BottleEntry(
        id: id,
        start: start,
        notes: notes,
        kind: MilkKind.breastMilk,
        volume: Volume(amount!, _unit),
      ),
      EntryKind.formula => BottleEntry(
        id: id,
        start: start,
        notes: brandNotes,
        kind: MilkKind.formula,
        volume: Volume(amount!, _unit),
        brand: _brandToStore,
      ),
      EntryKind.pump => PumpEntry(
        id: id,
        start: start,
        notes: notes,
        volume: Volume(amount!, _unit),
      ),
      EntryKind.solids => SolidsEntry(id: id, start: start, notes: notes),
      EntryKind.sleep => SleepEntry(
        id: id,
        start: start,
        notes: notes,
        end: end,
      ),
      EntryKind.breastFeed => BreastFeedEntry(
        id: id,
        start: start,
        notes: notes,
      ),
    });
  }

  @override
  Widget build(BuildContext context) {
    final clock = widget.ready.clock;
    final start = _start;
    final end = _end;
    final onCancel = widget.onCancel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickerField(
          label: 'Start Time',
          value: start == null ? null : clock.fieldTime(start),
          onTap: () async {
            final time = await pickPastTime(context, clock, start);
            if (time != null) setState(() => _start = time);
          },
        ),
        if (widget.kind == EntryKind.sleep)
          PickerField(
            label: 'End Time (optional)',
            value: end == null ? null : clock.fieldTime(end),
            onTap: () async {
              final time = await pickPastTime(context, clock, end);
              if (time != null) setState(() => _end = time);
            },
            onClear: () => setState(() => _end = null),
          ),
        if (widget.kind == EntryKind.diaper)
          LabeledField(
            'Type',
            child: Select<DiaperKind>(
              value: _diaper,
              options: {
                for (final kind in DiaperKind.values) kind: kind.stored,
              },
              onChanged: (kind) => setState(() => _diaper = kind),
            ),
          ),
        if (widget.kind.hasVolume)
          LabeledField(
            'Amount',
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(hintText: '0.00'),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 70,
                  child: Select<VolumeUnit>(
                    value: _unit,
                    options: {
                      for (final unit in VolumeUnit.values) unit: unit.name,
                    },
                    onChanged: _changeUnit,
                  ),
                ),
              ],
            ),
          ),
        if (widget.kind == EntryKind.formula)
          LabeledField(
            'Type',
            child: Select<String>(
              value: _brand,
              options: {
                for (final brand in {..._settings.brands, _brand, _otherBrand})
                  brand: brand,
              },
              onChanged: (brand) => setState(() => _brand = brand),
            ),
          ),
        LabeledField(
          'Notes',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.kind == EntryKind.formula)
                Container(
                  margin: const EdgeInsets.only(bottom: 5),
                  padding: const EdgeInsets.fromLTRB(8, 5, 5, 5),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: context.colors.faintText),
                    ),
                  ),
                  child: Text(
                    'Type: $_brand',
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: context.colors.mutedText,
                    ),
                  ),
                ),
              TextField(
                controller: _notes,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Optional notes...',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (onCancel == null)
          AppButton('Add Entry', tone: ButtonTone.primary, onPressed: _submit)
        else
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: AppButton(
                  'Save',
                  tone: ButtonTone.primary,
                  onPressed: _submit,
                ),
              ),
              Expanded(child: AppButton('Cancel', onPressed: onCancel)),
            ],
          ),
        if (_problem != null) StatusBox.error(_problem!),
      ],
    );
  }
}
