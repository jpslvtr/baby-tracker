import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/family_settings.dart';
import '../services/family_clock.dart';
import 'common.dart';

/// Edits a family's settings. Used for both first setup and later changes.
class SettingsForm extends StatefulWidget {
  const SettingsForm({
    super.key,
    required this.initial,
    required this.saveLabel,
    required this.onSave,
  });

  /// Null during first setup, when the birth date is still unknown.
  final FamilySettings? initial;
  final String saveLabel;
  final Future<void> Function(FamilySettings settings) onSave;

  @override
  State<SettingsForm> createState() => SettingsFormState();
}

class SettingsFormState extends State<SettingsForm> {
  late final _name = TextEditingController(text: widget.initial?.babyName);
  late final _brands = TextEditingController(
    text: widget.initial?.brands.join(', '),
  );
  late CalendarDay? _birthDate = widget.initial?.birthDate;
  late String? _zone = widget.initial?.timeZone;
  late VolumeUnit _unit = widget.initial?.unit ?? VolumeUnit.oz;
  late FeatureState _breastMilk = widget.initial?.breastMilk ?? FeatureState.on;
  late FeatureState _formula = widget.initial?.formula ?? FeatureState.on;
  late FeatureState _solids = widget.initial?.solids ?? FeatureState.off;
  late FeatureState _sleep = widget.initial?.sleep ?? FeatureState.on;
  late FeatureState _pumping = widget.initial?.pumping ?? FeatureState.off;
  late FeatureState _vitaminD = widget.initial?.vitaminD ?? FeatureState.off;
  late int _dayStart = widget.initial?.dayStartHour ?? 7;
  late int _nightStart = widget.initial?.nightStartHour ?? 19;
  late double? _nextFeed = widget.initial?.nextFeedHours;
  late double _nextPump = widget.initial?.nextPumpHours ?? 4;
  bool _saving = false;

  /// Fills in the phone's zone during first setup.
  void suggestZone(String zone) {
    if (_zone == null && mounted) setState(() => _zone = zone);
  }

  @override
  void dispose() {
    _name.dispose();
    _brands.dispose();
    super.dispose();
  }

  static List<String> _splitBrands(String text) => {
    for (final brand in text.split(','))
      if (brand.trim().isNotEmpty && brand.trim() != 'Other') brand.trim(),
  }.toList();

  Future<void> _save() async {
    final birthDate = _birthDate;
    final zone = _zone;
    if (birthDate == null) {
      return showMessage(context, 'Choose the birth date.');
    }
    if (zone == null) return showMessage(context, 'Choose a time zone.');
    if (_dayStart >= _nightStart) {
      return showMessage(context, 'The day must start before the night.');
    }

    final brands = _splitBrands(_brands.text);
    final initial = widget.initial;
    setState(() => _saving = true);
    await attempt(
      context,
      () => widget.onSave(
        FamilySettings(
          babyName: _name.text.trim(),
          birthDate: birthDate,
          timeZone: zone,
          unit: _unit,
          breastMilk: _breastMilk,
          formula: _formula,
          solids: _solids,
          sleep: _sleep,
          pumping: _pumping,
          vitaminD: _vitaminD,
          brands: brands,
          // Old bottles keep their brand after it leaves the list.
          pastBrands: {
            ...?initial?.pastBrands,
            ...?initial?.brands,
          }.difference(brands.toSet()).toList(),
          dayStartHour: _dayStart,
          nightStartHour: _nightStart,
          nextFeedHours: _nextFeed,
          nextPumpHours: _nextPump,
        ),
      ),
      failure: 'Could not save. Please try again.',
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Baby\'s name (optional)'),
      ),
      const SizedBox(height: 6),
      PickerField(
        label: 'Birth date',
        value: _birthDate == null ? null : FamilyClock.longDay(_birthDate!),
        onTap: () async {
          final now = DateTime.now();
          final today = CalendarDay(now.year, now.month, now.day);
          final day = await pickDay(
            context,
            initial: _birthDate ?? today,
            last: today,
          );
          if (day != null) setState(() => _birthDate = day);
        },
      ),
      PickerField(
        label: 'Time zone',
        value: _zone,
        onTap: () async {
          final zone = await pickZone(context);
          if (zone != null) setState(() => _zone = zone);
        },
      ),
      _choice<VolumeUnit>('Bottle units', _unit, {
        for (final unit in VolumeUnit.values) unit: unit.name,
      }, (value) => _unit = value),
      const _Heading('What to track'),
      const Text('Archived hides a feature from Add but keeps its history.'),
      _feature('Breast milk bottles', _breastMilk, (v) => _breastMilk = v),
      _feature('Formula bottles', _formula, (v) => _formula = v),
      if (_formula.isVisible)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TextField(
            controller: _brands,
            decoration: const InputDecoration(
              labelText: 'Formula brands, separated by commas',
            ),
          ),
        ),
      if (_breastMilk.isAddable || _formula.isAddable)
        _choice<double?>('Show next feed times', _nextFeed, {
          null: 'Off',
          for (final hours in _hoursWith(_nextFeed))
            hours: 'Every ${_plain(hours)} hours',
        }, (value) => _nextFeed = value),
      _feature('Sleep', _sleep, (v) => _sleep = v),
      if (_sleep.isVisible) ...[
        _choice<int>('Day starts', _dayStart, {
          for (var hour = 0; hour < 24; hour++) hour: hourLabel(hour),
        }, (value) => _dayStart = value),
        _choice<int>('Night starts', _nightStart, {
          for (var hour = 0; hour < 24; hour++) hour: hourLabel(hour),
        }, (value) => _nightStart = value),
      ],
      _feature('Solids', _solids, (v) => _solids = v),
      _feature('Pumping', _pumping, (v) => _pumping = v),
      if (_pumping.isAddable)
        _choice<double>('Time between pumps', _nextPump, {
          for (final hours in _hoursWith(_nextPump))
            hours: '${_plain(hours)} hours',
        }, (value) => _nextPump = value),
      _feature('Vitamin D', _vitaminD, (v) => _vitaminD = v),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Saving...' : widget.saveLabel),
      ),
    ],
  );

  /// The usual intervals, plus a stored one that is not among them.
  static List<double> _hoursWith(double? current) =>
      {for (var half = 2; half <= 16; half++) half / 2, ?current}.toList()
        ..sort();

  static String _plain(double hours) =>
      hours == hours.roundToDouble() ? '${hours.round()}' : '$hours';

  Widget _feature(
    String label,
    FeatureState value,
    void Function(FeatureState) assign,
  ) => _choice<FeatureState>(label, value, const {
    FeatureState.on: 'On',
    FeatureState.archived: 'Archived',
    FeatureState.off: 'Off',
  }, assign);

  Widget _choice<T>(
    String label,
    T value,
    Map<T, String> options,
    void Function(T) assign,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final option in options.entries)
          DropdownMenuItem(value: option.key, child: Text(option.value)),
      ],
      onChanged: (picked) => setState(() => assign(picked as T)),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

Future<String?> pickZone(BuildContext context) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const _ZoneList(),
);

class _ZoneList extends StatefulWidget {
  const _ZoneList();

  @override
  State<_ZoneList> createState() => _ZoneListState();
}

class _ZoneListState extends State<_ZoneList> {
  static final _all =
      tz.timeZoneDatabase.locations.keys
          .where((name) => name.contains('/'))
          .toList()
        ..sort();
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final search = _search.toLowerCase().replaceAll(' ', '_');
    final matches = _all
        .where((name) => name.toLowerCase().contains(search))
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Search by city'),
            onChanged: (value) => setState(() => _search = value),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: matches.length,
              itemBuilder: (context, index) => ListTile(
                title: Text(matches[index].replaceAll('_', ' ')),
                onTap: () => Navigator.pop(context, matches[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
