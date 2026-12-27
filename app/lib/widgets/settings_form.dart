import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../theme.dart';
import 'brand_sheet.dart';
import 'common.dart';
import 'controls.dart';

/// Edits a family's settings. First setup saves them all at once with a
/// button. After that, each change saves as it is made.
class SettingsForm extends StatefulWidget {
  /// [hasHistory] is whether the family already has entries.
  const SettingsForm.setup({
    super.key,
    required bool hasHistory,
    required Future<void> Function(FamilySettings settings) this.onStart,
  }) : saved = null,
       onChanged = null,
       _keepsHistory = hasHistory;

  const SettingsForm.edit({
    super.key,
    required FamilySettings this.saved,
    required void Function(FamilySettings settings) this.onChanged,
  }) : onStart = null,
       _keepsHistory = true;

  final FamilySettings? saved;
  final Future<void> Function(FamilySettings settings)? onStart;
  final void Function(FamilySettings settings)? onChanged;

  /// Whether what is turned off still shows its past entries.
  final bool _keepsHistory;

  @override
  State<SettingsForm> createState() => SettingsFormState();
}

class SettingsFormState extends State<SettingsForm> {
  final _name = TextEditingController();
  CalendarDay? _birthDate;
  String? _zone;
  VolumeUnit _unit = VolumeUnit.oz;
  FeatureState _diapers = FeatureState.on;
  FeatureState _breastMilk = FeatureState.on;
  FeatureState _formula = FeatureState.on;
  FeatureState _sleep = FeatureState.on;
  late FeatureState _solids = _off;
  late FeatureState _pumping = _off;
  late FeatureState _vitaminD = _off;
  List<String> _brands = const [];
  int _dayStart = 7;
  int _nightStart = 19;
  double? _nextFeed;
  double _nextPump = 4;
  bool _starting = false;
  bool _isTyping = false;

  FeatureState get _off =>
      widget._keepsHistory ? FeatureState.archived : FeatureState.off;

  /// Fills in the phone's zone during first setup.
  void suggestZone(String zone) {
    if (_zone == null && mounted) setState(() => _zone = zone);
  }

  @override
  void initState() {
    super.initState();
    _showSaved();
  }

  /// Another parent may change the settings while this is open.
  @override
  void didUpdateWidget(SettingsForm old) {
    super.didUpdateWidget(old);
    if (!identical(old.saved, widget.saved)) _showSaved();
  }

  void _showSaved() {
    final saved = widget.saved;
    if (saved == null) return;
    _birthDate = saved.birthDate;
    _zone = saved.timeZone;
    _unit = saved.unit;
    _diapers = saved.diapers;
    _breastMilk = saved.breastMilk;
    _formula = saved.formula;
    _solids = saved.solids;
    _sleep = saved.sleep;
    _pumping = saved.pumping;
    _vitaminD = saved.vitaminD;
    _brands = saved.brands;
    _dayStart = saved.dayStartHour;
    _nightStart = saved.nightStartHour;
    _nextFeed = saved.nextFeedHours;
    _nextPump = saved.nextPumpHours;
    if (!_isTyping) _name.text = saved.babyName;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  FamilySettings _settings(CalendarDay birthDate, String zone) {
    final saved = widget.saved;
    return FamilySettings(
      babyName: _name.text.trim(),
      birthDate: birthDate,
      timeZone: zone,
      unit: _unit,
      diapers: _diapers,
      breastMilk: _breastMilk,
      formula: _formula,
      solids: _solids,
      sleep: _sleep,
      pumping: _pumping,
      vitaminD: _vitaminD,
      brands: _brands,
      // Old bottles keep their brand after it leaves the list.
      pastBrands: {
        ...?saved?.pastBrands,
        ...?saved?.brands,
      }.difference(_brands.toSet()).toList(),
      dayStartHour: _dayStart,
      nightStartHour: _nightStart,
      nextFeedHours: _nextFeed,
      nextPumpHours: _nextPump,
    );
  }

  void _change(VoidCallback change) {
    setState(change);
    _saveChange();
  }

  void _saveChange() {
    final birthDate = _birthDate;
    final zone = _zone;
    if (birthDate == null || zone == null) return;
    widget.onChanged?.call(_settings(birthDate, zone));
  }

  Future<void> _start() async {
    final birthDate = _birthDate;
    final zone = _zone;
    if (birthDate == null) {
      return showMessage(context, 'Choose the birth date.');
    }
    if (zone == null) return showMessage(context, 'Choose a time zone.');
    setState(() => _starting = true);
    await attempt(
      context,
      () => widget.onStart!(_settings(birthDate, zone)),
      failure: 'Could not save. Please try again.',
    );
    if (mounted) setState(() => _starting = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Section.rows(
        title: 'Your Baby',
        rows: [
          _textRow('Name', _name, hint: 'Optional'),
          SettingRow.picker(
            'Birth Date',
            value: _birthDate == null
                ? 'Choose'
                : FamilyClock.fieldDay(_birthDate!),
            onTap: () async {
              final now = DateTime.now();
              final today = CalendarDay(now.year, now.month, now.day);
              final day = await pickDay(
                context,
                initial: _birthDate ?? today,
                last: today,
              );
              if (day != null) _change(() => _birthDate = day);
            },
          ),
          SettingRow.picker(
            'Time Zone',
            value: _zone?.split('/').last.replaceAll('_', ' ') ?? 'Choose',
            onTap: () async {
              final zone = await pickZone(context);
              if (zone != null) _change(() => _zone = zone);
            },
          ),
        ],
      ),
      Section.rows(
        title: 'What to Track',
        note: widget._keepsHistory
            ? 'Turning something off keeps its past entries.'
            : null,
        rows: [
          Row(
            children: [
              Expanded(child: _allFeatures('Turn on all', on: true)),
              Expanded(child: _allFeatures('Turn off all', on: false)),
            ],
          ),
          _feature('Diapers', _diapers, (v) => _diapers = v),
          _feature('Breast Milk Bottles', _breastMilk, (v) => _breastMilk = v),
          _feature('Formula Bottles', _formula, (v) => _formula = v),
          _feature('Sleep', _sleep, (v) => _sleep = v),
          _feature('Solids', _solids, (v) => _solids = v),
          _feature('Pumping', _pumping, (v) => _pumping = v),
          _feature('Vitamin D', _vitaminD, (v) => _vitaminD = v),
        ],
      ),
      if (_breastMilk.isAddable || _formula.isAddable || _pumping.isAddable)
        Section.rows(
          title: 'Feeding',
          note: _brands.length > 1 && _formula.isAddable
              ? 'New bottles start with ${_brands.first}.'
              : null,
          rows: [
            SettingRow(
              'Units',
              trailing: Segmented<VolumeUnit>(
                value: _unit,
                options: {
                  for (final unit in VolumeUnit.values) unit: unit.name,
                },
                onChanged: (unit) => _change(() => _unit = unit),
              ),
            ),
            if (_formula.isAddable)
              SettingRow.picker(
                'Formula Brands',
                value: _brands.isEmpty ? 'Choose' : _brands.join(', '),
                onTap: () => pickBrands(
                  context,
                  picked: _brands,
                  past: widget.saved?.pastBrands ?? const [],
                  onChanged: (brands) => _change(() => _brands = brands),
                ),
              ),
            if (_breastMilk.isAddable || _formula.isAddable)
              SettingRow.choice<double?>(
                context,
                'Next Feed Times',
                value: _nextFeed,
                options: {
                  null: 'Off',
                  for (final hours in _hoursWith(_nextFeed))
                    hours: _every(hours),
                },
                onChanged: (hours) => _change(() => _nextFeed = hours),
              ),
            if (_pumping.isAddable)
              SettingRow.choice<double>(
                context,
                'Next Pump Times',
                value: _nextPump,
                options: {
                  for (final hours in _hoursWith(_nextPump))
                    hours: _every(hours),
                },
                onChanged: (hours) => _change(() => _nextPump = hours),
              ),
          ],
        ),
      if (_sleep.isVisible)
        Section.rows(
          title: 'Sleep',
          rows: [
            // Each offers only hours that keep the day before the night.
            SettingRow.choice<int>(
              context,
              'Day Starts',
              value: _dayStart,
              options: {
                for (var hour = 0; hour < _nightStart; hour++)
                  hour: hourLabel(hour),
              },
              onChanged: (hour) => _change(() => _dayStart = hour),
            ),
            SettingRow.choice<int>(
              context,
              'Night Starts',
              value: _nightStart,
              options: {
                for (var hour = _dayStart + 1; hour < 24; hour++)
                  hour: hourLabel(hour),
              },
              onChanged: (hour) => _change(() => _nightStart = hour),
            ),
          ],
        ),
      if (widget.onStart != null)
        AppButton(
          _starting ? 'Saving...' : 'Start tracking',
          tone: ButtonTone.primary,
          onPressed: _starting ? null : _start,
        ),
    ],
  );

  /// The usual intervals, plus a stored one that is not among them.
  static List<double> _hoursWith(double? current) =>
      {for (var half = 2; half <= 16; half++) half / 2, ?current}.toList()
        ..sort();

  static String _plain(double hours) =>
      hours == hours.roundToDouble() ? '${hours.round()}' : '$hours';

  static String _every(double hours) =>
      hours == 1 ? 'Every hour' : 'Every ${_plain(hours)} hours';

  /// Grey when there is nothing left to turn on or off.
  Widget _allFeatures(String label, {required bool on}) {
    final isDone = [
      _diapers,
      _breastMilk,
      _formula,
      _sleep,
      _solids,
      _pumping,
      _vitaminD,
    ].every((state) => state.isAddable == on);
    return SettingRow(
      label,
      color: isDone ? context.colors.mutedText : null,
      onTap: isDone
          ? null
          : () => _change(() {
              final state = on ? FeatureState.on : _off;
              _diapers = state;
              _breastMilk = state;
              _formula = state;
              _sleep = state;
              _solids = state;
              _pumping = state;
              _vitaminD = state;
            }),
    );
  }

  Widget _feature(
    String label,
    FeatureState state,
    void Function(FeatureState) assign,
  ) {
    void toggle(bool on) => _change(() => assign(on ? FeatureState.on : _off));
    return SettingRow(
      label,
      trailing: SizedBox(
        height: 33,
        child: FittedBox(
          child: Switch.adaptive(
            value: state.isAddable,
            activeTrackColor: const Color(0xFF34C759),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: toggle,
          ),
        ),
      ),
      onTap: () => toggle(!state.isAddable),
    );
  }

  /// Saves when the person is done typing, not on every letter.
  Widget _textRow(String label, TextEditingController text, {String? hint}) =>
      SettingRow(
        label,
        trailing: Focus(
          canRequestFocus: false,
          onFocusChange: (focused) {
            _isTyping = focused;
            if (!focused) _saveChange();
          },
          child: TextField(
            controller: text,
            textAlign: TextAlign.right,
            textCapitalization: TextCapitalization.words,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: InputDecoration(
              hintText: hint,
              filled: false,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
      );
}

Future<String?> pickZone(BuildContext context) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  sheetAnimationStyle: quickSheet,
  showDragHandle: true,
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
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.4,
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(hintText: 'Search by city'),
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
      ),
    );
  }
}
