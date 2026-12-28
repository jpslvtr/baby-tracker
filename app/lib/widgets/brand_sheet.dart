import 'package:flutter/material.dart';

import '../theme.dart';
import 'controls.dart';

const _commonBrands = [
  'Similac',
  'Enfamil',
  'Gerber Good Start',
  'Kendamil',
  "Parent's Choice",
  'Kirkland Signature',
  'Up & Up',
  'Bobbie',
  'Bubs',
  "Earth's Best",
];

/// Slides up the list of formula brands. Changes are reported one brand at a
/// time, so that they do not undo what someone else changes meanwhile.
Future<void> pickBrands(
  BuildContext context, {
  required List<String> picked,
  required List<String> past,
  required BrandChanges changes,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    sheetAnimationStyle: quickSheet,
    builder: (_) => _BrandSheet(picked: picked, past: past, changes: changes),
  );
}

class BrandChanges {
  const BrandChanges({
    required this.onPicked,
    required this.onDeleted,
    this.isUsed,
  });

  final void Function(String brand, {required bool isPicked}) onPicked;
  final void Function(String brand) onDeleted;

  /// Null while there are no bottles yet.
  final Future<bool> Function(String brand)? isUsed;
}

class _BrandSheet extends StatefulWidget {
  const _BrandSheet({
    required this.picked,
    required this.past,
    required this.changes,
  });

  final List<String> picked;
  final List<String> past;
  final BrandChanges changes;

  @override
  State<_BrandSheet> createState() => _BrandSheetState();
}

class _BrandSheetState extends State<_BrandSheet> {
  late final Set<String> _picked = {...widget.picked};
  String? _problem;

  /// The family's own brands come first, where a new one is easy to see.
  late List<String> _offered = [
    ...{
      ...widget.picked,
      ...widget.past,
    }.where((brand) => !_commonBrands.contains(brand)),
    ..._commonBrands,
  ];
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _pick(String brand, {required bool isPicked}) {
    setState(() {
      isPicked ? _picked.add(brand) : _picked.remove(brand);
      _problem = null;
    });
    widget.changes.onPicked(brand, isPicked: isPicked);
  }

  Future<void> _delete(String brand) async {
    final isUsed = widget.changes.isUsed;
    String? problem;
    try {
      if (isUsed != null && await isUsed(brand)) {
        problem = 'Past bottles use $brand, so it stays in this list.';
      }
    } catch (error) {
      debugPrint('Could not check the brand: $error');
      problem = 'Could not delete $brand. Check your connection.';
    }
    if (!mounted) return;
    setState(() {
      _problem = problem;
      if (problem == null) {
        _offered = [..._offered.where((other) => other != brand)];
      }
    });
    if (problem == null) widget.changes.onDeleted(brand);
  }

  void _addTyped() {
    final typed = _typed.text.trim();
    _typed.clear();
    // Every bottle already offers "Other".
    if (typed.isEmpty || typed.toLowerCase() == 'other') return;
    final known = _offered
        .where((brand) => brand.toLowerCase() == typed.toLowerCase())
        .firstOrNull;
    if (known == null) _offered = [typed, ..._offered];
    final brand = known ?? typed;
    if (!_picked.contains(brand)) _pick(brand, isPicked: true);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Closing by any means keeps what was typed.
    onPopInvokedWithResult: (_, _) => _addTyped(),
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _typed,
                textCapitalization: TextCapitalization.words,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: 'Add another brand',
                  suffixIconConstraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: controlHeight,
                  ),
                  suffixIcon: IconButton(
                    tooltip: 'Add brand',
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.add, size: 20),
                    onPressed: _addTyped,
                  ),
                ),
                // Keeps the keyboard up for the next brand.
                onEditingComplete: _addTyped,
              ),
            ),
            if (_problem case final problem?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: StatusBox.error(problem),
              ),
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.35,
              child: ListView.builder(
                itemExtent: optionHeight,
                itemCount: _offered.length,
                itemBuilder: (_, index) {
                  final brand = _offered[index];
                  final isPicked = _picked.contains(brand);
                  return OptionRow(
                    brand,
                    isPicked: isPicked,
                    onTap: () => _pick(brand, isPicked: !isPicked),
                    onDelete: isPicked || _commonBrands.contains(brand)
                        ? null
                        : () => _delete(brand),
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
