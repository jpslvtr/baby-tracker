import 'entry.dart';
import 'family_settings.dart';

enum EntryFilter {
  all('All Types'),
  bottles('Bottle - All'),
  breastMilk('Bottle - Breast Milk'),
  formula('Bottle - Formula'),
  diapers('Diaper - All'),
  pee('Diaper - Pee'),
  poo('Diaper - Poo'),
  pump('Pump'),
  sleep('Sleep'),
  solids('Solids');

  const EntryFilter(this.label);
  final String label;

  bool isOffered(FamilySettings settings) => switch (this) {
    bottles => settings.anyBottleVisible,
    breastMilk => settings.breastMilk.isVisible,
    formula => settings.formula.isVisible,
    pump => settings.pumping.isVisible,
    sleep => settings.sleep.isVisible,
    diapers || pee || poo => settings.diapers.isVisible,
    solids => settings.solids.isVisible,
    all => true,
  };

  bool matches(Entry entry) => switch (this) {
    all => true,
    bottles => entry is BottleEntry,
    breastMilk => entry is BottleEntry && entry.kind == MilkKind.breastMilk,
    formula => entry is BottleEntry && entry.kind == MilkKind.formula,
    diapers => entry is DiaperEntry,
    pee => entry is DiaperEntry && entry.kind.hasPee,
    poo => entry is DiaperEntry && entry.kind.hasPoo,
    pump => entry is PumpEntry,
    sleep => entry is SleepEntry,
    solids => entry is SolidsEntry,
  };
}
