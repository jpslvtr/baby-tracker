// Runs the whole app against the local Firebase emulators. See README.md.
import 'package:babytracker/main.dart' as app;
import 'package:babytracker/widgets/controls.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('two parents share a family', (tester) async {
    expect(
      const bool.fromEnvironment('EMULATOR'),
      isTrue,
      reason: 'Run with --dart-define=EMULATOR=true',
    );

    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) return;
      }
      final shown = tester.widgetList<Text>(find.byType(Text));
      fail(
        'Never appeared: $finder\n'
        'On screen: ${shown.map((text) => text.data).join(' | ')}',
      );
    }

    Future<void> waitUntilGone(Finder finder) async {
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isEmpty) return;
      }
      fail('Never went away: $finder');
    }

    Future<void> tap(Finder finder) async {
      await waitFor(finder);
      // A message from the previous step can cover the button.
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .removeCurrentSnackBar();
      await tester.ensureVisible(finder.first);
      await tester.pumpAndSettle();
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }

    Future<void> openPicker(String label) => tap(
      find.descendant(
        of: find.widgetWithText(PickerField, label.toUpperCase()),
        matching: find.byType(InkWell),
      ),
    );
    Future<void> tapText(String text) => tap(find.text(text));
    Finder field(String label) => find.descendant(
      of: find.ancestor(
        of: find.text(label.toUpperCase()),
        matching: find.byType(LabeledField),
      ),
      matching: find.byType(TextField),
    );
    Finder stat(String label, String value) => find.descendant(
      of: find.widgetWithText(StatRow, label),
      matching: find.text(value),
    );
    Finder button(String label) => find.widgetWithText(AppButton, label);

    Future<void> type(String label, String text) async {
      await waitFor(field(label));
      await tester.ensureVisible(field(label));
      await tester.enterText(field(label), text);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    Future<void> choose(String label, String option) async {
      await tap(
        find.descendant(
          of: find.ancestor(
            of: find.text(label.toUpperCase()),
            matching: find.byType(LabeledField),
          ),
          matching: find.byWidgetPredicate(
            (widget) => widget is DropdownButtonFormField,
          ),
        ),
      );
      await tap(find.text(option).last);
    }

    Future<void> add(String type) => choose('Entry Type', type);

    Future<void> createAccount(String email) async {
      await tapText('Use email instead');
      await tapText('Create a new account');
      await type('Email', email);
      await type('Password', 'local-test');
      await tapText('Create account');
      await waitFor(find.text('Join your family'));
    }

    Future<void> scrollTo(Finder finder) async {
      await tester.dragUntilVisible(
        finder,
        find.byType(Scrollable).first,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
    }

    // Keep the simulator's own keyboard from overwriting typed text.
    tester.testTextInput.register();

    final run = DateTime.now().millisecondsSinceEpoch;
    final first = 'first-$run@example.com';
    final second = 'second-$run@example.com';
    await app.main();
    await tester.pump();
    await FirebaseAuth.instance.signOut();
    await waitFor(find.text('Use email instead'));

    // Mistakes are explained.
    await tapText('Use email instead');
    await type('Email', first);
    await type('Password', 'wrong-password');
    await tap(button('Sign in'));
    await waitFor(find.byType(SnackBar));
    await FirebaseAuth.instance.signOut();
    await tapText('Create a new account');
    await type('Password', 'local-test');
    await tapText('Create account');

    await waitFor(find.text('Join your family'));
    await type('Invite Code', 'ABCD2345');
    await tapText('Join');
    await waitFor(find.textContaining('not valid or has expired'));
    await tapText('Start tracking');
    await waitFor(find.text('Choose the birth date.'));

    // Set up with every feature on.
    await type('Baby\'s Name (optional)', 'Robin');
    await openPicker('Birth Date');
    await tapText('Done');
    await type('Formula Brands, separated by commas', 'Brand A, Brand B');
    await choose('Show Next Feed Times', 'Every 3 hours');
    await choose('Solids', 'On');
    await choose('Pumping', 'On');
    await choose('Vitamin D', 'On');
    await tapText('Start tracking');
    await waitFor(find.text("Robin's Tracker"));

    final user = FirebaseAuth.instance.currentUser!;
    final db = FirebaseFirestore.instance;
    final familyId = (await db.doc('users/${user.uid}').get())
        .data()!['familyId'];
    final entries = db.collection('families/$familyId/entries');
    Future<Map<String, dynamic>> stored(String type, [String? subType]) async {
      final docs = (await entries.where('type', isEqualTo: type).get()).docs;
      return docs
          .map((doc) => doc.data())
          .firstWhere((data) => subType == null || data['subType'] == subType);
    }

    // Add one of everything.
    await tap(button('Add Entry').last);
    await waitFor(find.text('Select an entry type first'));
    await add('Diaper');
    await choose('Type', 'Mixed');
    await tap(button('Add Entry').last);
    await waitFor(find.text('Entry added successfully!'));
    expect((await stored('Diaper'))['diaperType'], 'Mixed');

    await add('Bottle - Formula');
    await tap(button('Add Entry').last);
    await waitFor(find.text('Amount must be greater than 0'));
    await type('Amount', '4');
    await tapText('oz');
    await tap(find.text('ml').last);
    expect(find.text('118.29'), findsOneWidget);
    await tapText('ml');
    await tap(find.text('oz').last);
    await type('Amount', '4.5');
    await choose('Type', 'Brand B');
    await type('Notes', 'half asleep');
    await tap(button('Add Entry').last);
    await waitFor(find.textContaining('Next bottles:'));
    final formula = await stored('Feed', 'Formula');
    expect(formula['amount'], 4.5);
    expect(formula['formulaType'], 'Brand B');
    expect(formula['notes'], 'Brand B\nhalf asleep');

    await add('Bottle - Breast Milk');
    await type('Amount', '3');
    await tap(button('Add Entry').last);
    expect((await stored('Feed', 'Breast Milk'))['amount'], 3);

    await add('Pump');
    await type('Amount', '100');
    await tap(button('Add Entry').last);
    expect((await stored('Pump'))['amount'], 100);

    await add('Solids');
    await type('Notes', 'banana');
    await tap(button('Add Entry').last);
    expect((await stored('Solids'))['notes'], 'banana');

    await add('Sleep');
    await tap(button('Add Entry').last);
    await waitFor(find.text('Start time is required'));
    await openPicker('Start Time');
    await tapText('Done');
    await tap(button('Add Entry').last);
    await waitFor(find.text('TIME ASLEEP'));
    expect((await stored('Sleep'))['endTime'], isNull);
    await add('Sleep');
    await tapText('End Sleep Now');
    await waitFor(find.text('TIME AWAKE'));
    expect((await stored('Sleep'))['endTime'], isA<Timestamp>());

    await tapText('Record Vitamin D drop');
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      (await db.collection('families/$familyId/vitaminD').get()).docs.single
          .data()['given'],
      true,
    );
    expect(
      (await db.doc('families/$familyId/meta/lastChange').get()).exists,
      isTrue,
    );

    // Filter, edit and delete.
    await tapText('Data');
    await waitFor(find.text('Yes'));
    await waitFor(stat('Total Milk Volume', '7.5 oz / 222 ml'));
    await choose('Filter by Type', 'Bottle - Formula');
    await scrollTo(find.textContaining('half asleep'));
    await tapText('Edit');
    await waitFor(find.text('Edit Entry'));
    expect(find.text('half asleep'), findsOneWidget);
    await tapText('Cancel');
    await tapText('Edit');
    await type('Amount', '5');
    await tapText('Save');
    await waitFor(find.textContaining('5.0 oz / 148 ml'));
    expect((await stored('Feed', 'Formula'))['notes'], 'Brand B\nhalf asleep');

    await scrollTo(button('Delete'));
    await tap(button('Delete'));
    await tapText('Cancel');
    expect(button('Delete'), findsOneWidget);
    await tap(button('Delete'));
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await waitFor(find.text('No entries match the selected filters.'));
    await choose('Filter by Type', 'All Types');
    await tapText('All Time');
    await waitFor(stat('Number of Feeds', '2'));
    await tapText('3 Days Ago');
    await waitFor(find.text('No entries found.'));

    // Graphs and the raw data.
    await tapText('Graphs');
    await tapText('Update Graph');
    await waitFor(find.textContaining('at least one data series'));
    for (final label in ['Bottle - All', 'Sleep (hrs, 7pm-7am)', 'Pump']) {
      await tap(find.widgetWithText(CheckRow, label));
    }
    await tapText('Update Graph');
    await waitFor(find.text('BABY TRACKER DATA'));
    await tapText('Show JSON Data');
    await waitFor(find.textContaining('"subType": "Breast Milk"'));
    await tapText('Diapers');
    await waitFor(find.textContaining('"diaperType": "Mixed"'));
    await tapText('Copy');
    await waitFor(find.text('Copied'));
    await tapText('Hide JSON Data');

    await tap(find.byIcon(Icons.settings));
    Brightness brightness() =>
        Theme.of(tester.element(find.text('Settings'))).brightness;
    await tap(button('Dark'));
    expect(brightness(), Brightness.dark);
    await tap(button('Light'));
    expect(brightness(), Brightness.light);

    // Invite a second parent.
    await tapText('Invite a family member');
    await waitFor(find.byType(SelectableText));
    final code = tester.widget<SelectableText>(find.byType(SelectableText));
    await tapText('Copy and close');
    await choose('Pumping', 'Archived');
    await tapText('Save changes');
    await waitFor(find.text('Saved'));
    await tapText('Sign out');

    await waitFor(find.text('Use email instead'));
    await createAccount(second);
    await type('Invite Code', code.data!.toLowerCase());
    await tapText('Join');
    await waitFor(find.text("Robin's Tracker"));
    expect(find.text('LAST PUMP'), findsNothing);
    await add('Diaper');
    await tap(button('Add Entry').last);
    await waitFor(find.text('Entry added successfully!'));
    expect((await entries.get()).docs.length, 6);

    // The second parent leaves, and the first still has everything.
    await tap(find.byIcon(Icons.settings));
    await tapText('Leave this family');
    await tap(find.widgetWithText(TextButton, 'Leave'));
    await waitFor(find.text('Join your family'));
    await tap(find.byTooltip('Account'));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await type('Password', 'wrong-password');
    await tapText('Continue');
    await waitFor(find.byType(SnackBar));
    expect(FirebaseAuth.instance.currentUser, isNotNull);
    await tap(find.byTooltip('Account'));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await type('Password', 'local-test');
    await tapText('Continue');
    await waitFor(find.text('Use email instead'));

    // The last parent deletes the account, and the data goes with it.
    await tapText('Use email instead');
    await type('Email', first);
    await type('Password', 'local-test');
    await tap(button('Sign in'));
    await waitFor(find.text("Robin's Tracker"));
    expect((await entries.get()).docs.length, 6);
    await tap(find.byIcon(Icons.settings));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await type('Password', 'local-test');
    await tapText('Continue');
    await waitUntilGone(find.text('Settings'));
    await waitFor(find.text('Use email instead'));
    expect(FirebaseAuth.instance.currentUser, isNull);
  });
}
