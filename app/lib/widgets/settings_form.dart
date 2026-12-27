import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/zone_search.dart';
import '../theme.dart';
import 'brand_sheet.dart';
import 'common.dart';
import 'controls.dart';
import 'zone_sheet.dart';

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
       isBrandUsed = null,
       _keepsHistory = hasHistory;

  const SettingsForm.edit({
    super.key,
    required FamilySettings this.saved,
    required void Function(FamilySettings settings) this.onChanged,
    required Future<bool> Function(String brand) this.isBrandUsed,
  }) : onStart = null,
       _keepsHistory = true;

  final FamilySettings? saved;
  final Future<void> Function(FamilySettings settings)? onStart;
  final void Function(FamilySettings settings)? onChanged;
  final Future<bool> Function(String brand)? isBrandUsed;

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
  List<String> _pastBrands = const [];
  int _dayStart = 7;
  int _nightStart = 19;
  double? _nextFeed;
  double _nextPump = 4;
  bool _starting = false;
  bool _isTyping = false;
  bool _needsBirthDate = false;
  final _babySection = GlobalKey();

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
    _pastBrands = saved.pastBrands;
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

  FamilySettings _settings(CalendarDay birthDate, String zone) =>
      FamilySettings(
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
        pastBrands: _pastBrands,
        dayStartHour: _dayStart,
        nightStartHour: _nightStart,
        nextFeedHours: _nextFeed,
        nextPumpHours: _nextPump,
      );

  void _pickBrand(String brand, {required bool isPicked}) => _change(() {
    final others = _brands.where((other) => other != brand);
    final past = _pastBrands.where((other) => other != brand);
    _brands = [...others, if (isPicked) brand];
    // Old bottles keep their brand after it leaves the list.
    _pastBrands = [...past, if (!isPicked) brand];
  });

  void _deleteBrand(String brand) => _change(() {
    _brands = [..._brands.where((other) => other != brand)];
    _pastBrands = [..._pastBrands.where((other) => other != brand)];
  });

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
      setState(() => _needsBirthDate = true);
      return Scrollable.ensureVisible(
        _babySection.currentContext!,
        duration: const Duration(milliseconds: 200),
      );
    }
    if (zone == null) return showMessage(context, 'Choose a time zone.');
    setState(() => _starting = true);
    await attempt(
      context,
      () => widget.onStart!(_settings(birthDate, zone)),
      failure: 'Could not save. Check your connection and try again.',
    );
    if (mounted) setState(() => _starting = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Section.rows(
        key: _babySection,
        title: 'Your Baby',
        note: widget.saved == null ? null : _otherZoneNote(context),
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
              if (day == null) return;
              _change(() {
                _birthDate = day;
                _needsBirthDate = false;
              });
            },
          ),
          if (_needsBirthDate)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: StatusBox.error('Choose the birth date'),
            ),
          SettingRow.picker(
            'Time Zone',
            value: _zone == null ? 'Choose' : zoneName(_zone!),
            onTap: () async {
              final zone = await pickZone(context, selected: _zone);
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
                  past: _pastBrands,
                  changes: BrandChanges(
                    onPicked: _pickBrand,
                    onDeleted: _deleteBrand,
                    isUsed: widget.isBrandUsed,
                  ),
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

  /// Explains why changing the family's zone may not change the times here.
  String? _otherZoneNote(BuildContext context) {
    final shown = context.watch<AppState>().displayZone;
    return shown == null || shown == _zone
        ? null
        : 'This phone shows times in ${zoneName(shown)}, which was picked on '
              'the home screen.';
  }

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
      labelAlign: on ? TextAlign.start : TextAlign.end,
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
            autocorrect: false,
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
