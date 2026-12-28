import 'package:burp_log/theme.dart';
import 'package:burp_log/widgets/controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<double>> heights(WidgetTester tester, double textScale) async {
    final controls = [
      AppButton('Add Entry', onPressed: () {}),
      AppButton('Today', fontSize: 11, onPressed: () {}),
      AppButton.icon('Settings', icon: Icons.settings, onPressed: () {}),
      Select(value: 1, options: const {1: 'Diaper'}, onChanged: (_) {}),
      Segmented(
        value: 1,
        options: const {1: 'Entries', 2: 'Week'},
        onChanged: (_) {},
      ),
      const TextField(),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: Column(
              children: [
                ...controls,
                PickerField(
                  label: 'End Date',
                  value: '12/28/2026',
                  onTap: () {},
                  onClear: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Without the label above it.
    final pickerBox = find.descendant(
      of: find.byType(PickerField),
      matching: find.byType(InkWell),
    );
    return [
      for (final control in controls)
        tester.getSize(find.byWidget(control)).height,
      tester.getSize(pickerBox.first).height,
    ];
  }

  testWidgets('every button and field is the same height', (tester) async {
    expect(await heights(tester, 1), everyElement(controlHeight));
  });

  testWidgets('buttons and fields grow to fit large text', (tester) async {
    final tall = await heights(tester, 3);
    // The icon does not grow with text.
    expect(tall..removeAt(2), everyElement(greaterThan(controlHeight)));
    expect(tester.takeException(), isNull);
  });
}
