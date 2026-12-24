// Runs the whole app against the local Firebase emulators. See README.md.
import 'package:babytracker/main.dart' as app;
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
      fail('Never appeared: $finder');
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

    Future<void> tapText(String text) => tap(find.text(text));
    Finder field(String label) => find.widgetWithText(TextField, label);

    Future<void> type(String label, String text) async {
      await waitFor(field(label));
      await tester.ensureVisible(field(label));
      await tester.enterText(field(label), text);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    Future<void> choose(String label, String option) async {
      await tap(
        find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate(
            (widget) => widget is DropdownButtonFormField,
          ),
        ),
      );
      await tap(find.text(option).last);
    }

    Future<void> openTab(String label) => tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );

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
    await tap(find.widgetWithText(FilledButton, 'Sign in'));
    await waitFor(find.byType(SnackBar));
    await FirebaseAuth.instance.signOut();
    await tapText('Create a new account');
    await type('Password', 'local-test');
    await tapText('Create account');

    await waitFor(find.text('Join your family'));
    await type('Invite code', 'ABCD2345');
    await tapText('Join');
    await waitFor(find.textContaining('not valid or has expired'));
    await tapText('Start tracking');
    await waitFor(find.text('Choose the birth date.'));

    // Set up with every feature on.
    await type('Baby\'s name (optional)', 'Robin');
    await tapText('Birth date');
    await tapText('Done');
    await type('Formula brands, separated by commas', 'Brand A, Brand B');
    await choose('Show next feed times', 'Every 3 hours');
    await choose('Solids', 'On');
    await choose('Pumping', 'On');
    await choose('Vitamin D', 'On');
    await tapText('Start tracking');
    await waitFor(find.widgetWithText(AppBar, 'Robin'));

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
    await tapText('Diaper');
    await tapText('Mixed');
    await tapText('Add entry');
    await waitFor(find.text('Diaper added'));
    expect((await stored('Diaper'))['diaperType'], 'Mixed');

    await tapText('Bottle - Formula');
    await tapText('Add entry');
    await waitFor(find.text('Enter an amount greater than 0.'));
    await type('Amount', '4');
    await tapText('ml');
    expect(find.text('118.29'), findsOneWidget);
    await tapText('oz');
    await type('Amount', '4.5');
    await choose('Brand', 'Brand B');
    await type('Notes (optional)', 'half asleep');
    await tapText('Add entry');
    await waitFor(find.textContaining('Next:'));
    final formula = await stored('Feed', 'Formula');
    expect(formula['amount'], 4.5);
    expect(formula['formulaType'], 'Brand B');
    expect(formula['notes'], 'Brand B\nhalf asleep');

    await tapText('Bottle - Breast Milk');
    await type('Amount', '3');
    await tapText('Add entry');
    expect((await stored('Feed', 'Breast Milk'))['amount'], 3);

    await tapText('Pump');
    await type('Amount', '100');
    await tapText('Add entry');
    expect((await stored('Pump'))['amount'], 100);

    await tapText('Solids');
    await type('Notes (optional)', 'banana');
    await tapText('Add entry');
    expect((await stored('Solids'))['notes'], 'banana');

    await tapText('Sleep');
    await tapText('Add entry');
    await waitFor(find.text('Time asleep'));
    expect((await stored('Sleep'))['endTime'], isNull);
    await tapText('Sleep');
    await tapText('Awake now');
    await waitFor(find.text('Time awake'));
    expect((await stored('Sleep'))['endTime'], isA<Timestamp>());

    await tapText('Vitamin D today');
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
    await openTab('Data');
    await waitFor(find.text('Vitamin D: Yes'));
    await waitFor(find.text('Total milk: 7.5 oz / 222 ml'));
    await choose('Type', 'Bottle - Formula');
    await scrollTo(find.textContaining('half asleep'));
    await tap(find.textContaining('half asleep'));
    await waitFor(find.text('Edit Bottle - Formula'));
    expect(find.text('half asleep'), findsOneWidget);
    await type('Amount', '5');
    await tapText('Save');
    await waitFor(find.textContaining('5.0 oz / 148 ml'));
    expect((await stored('Feed', 'Formula'))['notes'], 'Brand B\nhalf asleep');

    await scrollTo(find.byTooltip('Delete'));
    await tap(find.byTooltip('Delete'));
    await tapText('Cancel');
    expect(find.byTooltip('Delete'), findsOneWidget);
    await tap(find.byTooltip('Delete'));
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await waitFor(find.text('No entries for these dates.'));

    // Graphs draw for every period.
    await openTab('Graphs');
    for (final period in ['7 days', '90 days', 'All']) {
      await tapText(period);
    }
    for (final label in ['Formula (oz)', 'Sleep (hours)', 'Pumped (oz)']) {
      await tap(find.widgetWithText(FilterChip, label));
    }
    await tapText('Copy all entries as JSON');
    await waitFor(find.text('Copied'));

    // Invite a second parent.
    await tap(find.byTooltip('Settings'));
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
    await type('Invite code', code.data!.toLowerCase());
    await tapText('Join');
    await waitFor(find.widgetWithText(AppBar, 'Robin'));
    expect(find.widgetWithText(ChoiceChip, 'Pump'), findsNothing);
    await tapText('Diaper');
    await tapText('Add entry');
    await waitFor(find.text('Diaper added'));
    expect((await entries.get()).docs.length, 6);

    // The second parent leaves, and the first still has everything.
    await tap(find.byTooltip('Settings'));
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
    await tap(find.widgetWithText(FilledButton, 'Sign in'));
    await waitFor(find.widgetWithText(AppBar, 'Robin'));
    expect((await entries.get()).docs.length, 6);
    await tap(find.byTooltip('Settings'));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await type('Password', 'local-test');
    await tapText('Continue');
    await waitUntilGone(find.text('Settings'));
    await waitFor(find.text('Use email instead'));
    expect(FirebaseAuth.instance.currentUser, isNull);
  });
}
