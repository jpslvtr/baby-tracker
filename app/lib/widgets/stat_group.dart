import 'package:flutter/material.dart';

import '../models/entry.dart';
import '../models/entry_filter.dart';
import '../models/family_settings.dart';
import '../services/stats.dart';
import '../theme.dart';
import 'controls.dart';

class SmallPrint extends StatelessWidget {
  const SmallPrint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: 11, color: context.colors.faintText),
  );
}

/// A titled group of totals, used in the day cards and the summary.
class StatGroup extends StatelessWidget {
  const StatGroup(this.title, this.lines, {super.key, this.smallPrint});

  final String title;
  final List<(String label, String value)> lines;
  final String? smallPrint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MicroLabel(title),
        const SizedBox(height: 2),
        for (final (label, value) in lines) StatRow(label, value),
        if (smallPrint != null) SmallPrint(smallPrint!),
      ],
    ),
  );
}

/// Leaves out what [filter] does not cover, since it was not counted.
List<(String, String)> feedLines(
  Totals totals,
  FamilySettings settings, {
  EntryFilter filter = EntryFilter.all,
}) {
  bool covers(EntryFilter kind) =>
      filter == EntryFilter.all ||
      filter == kind ||
      filter == EntryFilter.bottles && kind != EntryFilter.solids;
  final countsMilk = covers(EntryFilter.bottles);
  return [
    if (settings.anyBottleAddable ||
        settings.solids.isAddable ||
        totals.feeds > 0)
      ('Number of Feeds', '${totals.feeds}'),
    if (covers(EntryFilter.breastMilk) &&
        settings.breastMilk.showsStat(totals.breastMilkOz))
      ('Breast Milk', Volume(totals.breastMilkOz, VolumeUnit.oz).label),
    if (covers(EntryFilter.formula) &&
        settings.formula.showsStat(totals.formulaOz))
      ('Formula', Volume(totals.formulaOz, VolumeUnit.oz).label),
    if (countsMilk && (settings.anyBottleAddable || totals.milkOz > 0))
      ('Total Milk Volume', Volume(totals.milkOz, VolumeUnit.oz).label),
    if (covers(EntryFilter.solids) && settings.solids.showsStat(totals.solids))
      ('Solid Sessions', '${totals.solids}'),
  ];
}

List<(String, String)> diaperLines(
  Totals totals, {
  EntryFilter filter = EntryFilter.all,
}) => [
  if (filter != EntryFilter.poo) ('Pee', '${totals.pee}'),
  if (filter != EntryFilter.pee) ('Poo', '${totals.poo}'),
];

List<(String, String)> pumpLines(Totals totals) => [
  ('Total volume', Volume(totals.pumpedOz, VolumeUnit.oz).label),
  ('Number of sessions', '${totals.pumps}'),
];
