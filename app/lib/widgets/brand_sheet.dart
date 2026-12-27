import 'package:flutter/material.dart';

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

/// Slides up the list of formula brands. [onChanged] gets every change.
Future<void> pickBrands(
  BuildContext context, {
  required List<String> picked,
  required List<String> past,
  required void Function(List<String> brands) onChanged,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    sheetAnimationStyle: quickSheet,
    builder: (_) =>
        _BrandSheet(picked: picked, past: past, onChanged: onChanged),
  );
}

class _BrandSheet extends StatefulWidget {
  const _BrandSheet({
    required this.picked,
    required this.past,
    required this.onChanged,
  });

  final List<String> picked;
  final List<String> past;
  final void Function(List<String> brands) onChanged;

  @override
  State<_BrandSheet> createState() => _BrandSheetState();
}

class _BrandSheetState extends State<_BrandSheet> {
  late List<String> _picked = widget.picked;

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

  void _pick(List<String> brands) {
    setState(() => _picked = brands);
    widget.onChanged(brands);
  }

  void _toggle(String brand) => _pick(
    _picked.contains(brand)
        ? [..._picked.where((other) => other != brand)]
        : [..._picked, brand],
  );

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
    if (!_picked.contains(brand)) _pick([..._picked, brand]);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                _addTyped();
                Navigator.pop(context);
              },
              child: const Text('Done'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _typed,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                hintText: 'Add another brand',
                suffixIcon: IconButton(
                  tooltip: 'Add brand',
                  icon: const Icon(Icons.add, size: 20),
                  onPressed: _addTyped,
                ),
              ),
              // Keeps the keyboard up for the next brand.
              onEditingComplete: _addTyped,
            ),
          ),
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.35,
            child: ListView.builder(
              itemExtent: optionHeight,
              itemCount: _offered.length,
              itemBuilder: (_, index) {
                final brand = _offered[index];
                return OptionRow(
                  brand,
                  isPicked: _picked.contains(brand),
                  onTap: () => _toggle(brand),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
