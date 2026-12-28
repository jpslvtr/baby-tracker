// Runs the whole app against the local Firebase emulators. See README.md.
import 'package:burp_log/main.dart' as app;
import 'package:burp_log/services/emulator_sign_in.dart';
import 'package:burp_log/widgets/common.dart';
import 'package:burp_log/widgets/controls.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

    Finder option(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );

    /// Scrolls the open list until [text] shows, then picks it.
    Future<void> pick(String text) async {
      await waitFor(find.byType(BottomSheet));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        option(text),
        50,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tap(option(text));
      await waitUntilGone(find.byType(BottomSheet));
    }

    Future<void> choose(String label, String option) async {
      await tap(
        find.descendant(
          of: find.ancestor(
            of: find.text(label.toUpperCase()),
            matching: find.byType(LabeledField),
          ),
          matching: find.byWidgetPredicate((widget) => widget is Select),
        ),
      );
      await pick(option);
    }

    final brandField = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    Finder settingRow(String label) => find.widgetWithText(SettingRow, label);
    bool isOn(String label) => tester
        .widget<Switch>(
          find.descendant(of: settingRow(label), matching: find.byType(Switch)),
        )
        .value;

    Future<void> typeSetting(String label, String text) async {
      final box = find.descendant(
        of: settingRow(label),
        matching: find.byType(TextField),
      );
      await tap(box);
      await tester.enterText(box, text);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    Future<void> add(String type) => choose('Entry Type', type);

    Future<void> signInAs(String email) async {
      emulatorEmail = email;
      await tapText('Continue with Google');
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
    await waitFor(find.text('Continue with Google'));

    await signInAs(first);
    await waitFor(find.text('Join your family'));
    await type('Invite Code', 'ABCD2345');
    await tapText('Join');
    await waitFor(find.textContaining('not valid'));
    await tapText('Start tracking');
    await waitFor(find.text('Choose the birth date'));

    // Set up with every feature on.
    await typeSetting('Name', 'Robin');
    await tap(settingRow('Birth Date'));
    await tapText('Done');
    await tap(settingRow('Solids'));
    await tap(settingRow('Pumping'));
    await tap(settingRow('Vitamin D'));
    await tap(settingRow('Formula Brands'));
    for (final brand in ['Brand A', 'Brand B']) {
      await tester.enterText(brandField, brand);
      await tap(find.byTooltip('Add brand'));
    }
    await tap(option('Similac'));
    await tapText('Done');
    await waitFor(find.text('Brand A, Brand B, Similac'));
    await tap(settingRow('Next Feed Times'));
    await pick('Every 3 hours');
    await tap(settingRow('Day Starts'));
    expect(option('7pm'), findsNothing);
    await pick('7am');
    await tapText('Start tracking');
    await waitFor(find.text("Robin's Day"));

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
    await pick('ml');
    expect(find.text('118.29'), findsOneWidget);
    await tapText('ml');
    await pick('oz');
    await type('Amount', '4.5');
    await choose('Type', 'Brand B');
    await type('Notes', 'half asleep');
    // The other parent logs the first sleep in days, and the form stays.
    final nap = await entries.add({
      'type': 'Sleep',
      'startTime': Timestamp.now(),
      'endTime': Timestamp.now(),
      'notes': '',
    });
    await waitUntilGone(find.text('No sleep recorded'));
    expect(find.text('half asleep'), findsOneWidget);
    await nap.delete();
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
    // Too much for one session, so it asks first.
    await tapText('Cancel');
    expect(
      (await entries.where('type', isEqualTo: 'Pump').get()).docs,
      isEmpty,
    );
    await tap(button('Add Entry').last);
    await tapText('Save Anyway');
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
    await tapText('Entries');
    await waitFor(stat('Total Milk Volume', '7.5 oz / 222 ml'));
    await choose('Filter by Type', 'Bottle - Formula');
    await scrollTo(find.textContaining('half asleep'));
    await tapText('Edit');
    await waitFor(find.text('Edit Entry'));
    expect(find.text('half asleep'), findsOneWidget);
    await tapText('Cancel');
    await tapText('Edit');
    await type('Amount', '5');
    // The other parent logs many entries, which rebuilds the list behind.
    final batch = db.batch();
    final added = [for (var i = 0; i < 30; i++) entries.doc()];
    for (final doc in added) {
      batch.set(doc, {
        'type': 'Feed',
        'subType': 'Formula',
        'startTime': Timestamp.now(),
        'amount': 1,
        'unit': 'oz',
        'notes': '',
      });
    }
    await batch.commit();
    await tester.pumpAndSettle();
    await tapText('Save');
    await Future.wait([for (final doc in added) doc.delete()]);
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

    // Graphs.
    await tapText('Graphs');
    await tapText('Update Graph');
    await waitFor(find.textContaining('at least one data series'));
    for (final label in ['Bottle - All', 'Sleep (hrs, 7pm-7pm)', 'Pump']) {
      await tap(find.widgetWithText(CheckRow, label));
    }
    await tapText('Update Graph');
    await waitFor(find.text('BURP LOG DATA'));

    await tap(find.byIcon(Icons.settings));
    Brightness brightness() =>
        Theme.of(tester.element(find.text('Settings'))).brightness;
    await tapText('Dark');
    expect(brightness(), Brightness.dark);
    await tapText('Light');
    expect(brightness(), Brightness.light);

    // Weeks can begin on any day. The phone may remember one from before.
    for (final (first, last) in [
      ('Monday', 'Sunday'),
      ('Sunday', 'Saturday'),
    ]) {
      await tap(settingRow('Start On'));
      await pick(first);
      await waitFor(find.textContaining('each week runs $first to $last'));
    }

    // The share sheet itself belongs to iOS, so only the way to it is tested.
    await tapText('Export entries');
    for (final label in [
      'Bottle - Breast Milk',
      'Bottle - Formula',
      'Diaper - All',
      'Pump',
      'Sleep',
      'Solids',
      'Vitamin D',
    ]) {
      await tap(find.widgetWithText(CheckRow, label));
    }
    await tapText('Export JSON');
    await waitFor(find.text('Please select at least one type'));
    await tap(find.byType(BackButton));

    // Invite a second parent.
    await tapText('Invite a family member');
    await waitFor(find.byType(SelectableText));
    final code = tester.widget<SelectableText>(find.byType(SelectableText));
    await tapText('Copy and close');
    // Each change saves by itself, and turning something off keeps its past.
    Future<Map<String, dynamic>> settings() async =>
        (await db.doc('families/$familyId').get()).data()!['settings'];
    expect(isOn('Pumping'), isTrue);
    await tap(settingRow('Pumping'));
    expect(isOn('Pumping'), isFalse);
    expect((await settings())['pumping'], 'archived');
    expect(settingRow('Next Pump Times'), findsNothing);
    await tap(settingRow('Formula Brands'));
    await tap(option('Brand A'));
    // A brand already listed is picked, not added twice.
    await tester.enterText(brandField, 'similac');
    await tapText('Done');
    expect((await settings())['brands'], ['Brand B', 'Similac']);
    expect((await settings())['pastBrands'], ['Brand A']);

    // A mistyped brand can be deleted, but not one that a bottle uses.
    final bottle = await entries.add({
      'type': 'Feed',
      'subType': 'Formula',
      'startTime': Timestamp.now(),
      'amount': 4,
      'unit': 'oz',
      'formulaType': 'Brand B',
      'notes': 'Brand B\n',
    });
    await tap(settingRow('Formula Brands'));
    await tester.enterText(brandField, 'Simlac');
    await tap(find.byTooltip('Add brand'));
    await tap(option('Simlac'));
    await tap(find.byTooltip('Delete Simlac'));
    await waitUntilGone(option('Simlac'));
    await tap(option('Brand B'));
    await tap(find.byTooltip('Delete Brand B'));
    await waitFor(find.textContaining('Past bottles use Brand B'));
    await bottle.delete();
    // Meanwhile another phone changes something else, which stays.
    await db.doc('families/$familyId').set({
      'settings': {'unit': 'ml'},
    }, SetOptions(merge: true));
    await tap(option('Brand B'));
    await tapText('Done');
    expect((await settings())['brands'], ['Similac', 'Brand B']);
    expect((await settings())['pastBrands'], ['Brand A']);
    expect((await settings())['unit'], 'ml');

    // With everything off, nothing is left to time or add.
    const features = [
      'Diapers',
      'Breast Milk Bottles',
      'Formula Bottles',
      'Sleep',
      'Solids',
      'Vitamin D',
    ];
    // One is already off, and this leaves it off.
    await tap(settingRow('Turn off all'));
    expect(features.any(isOn), isFalse);
    await tap(find.byType(BackButton));
    await tapText('Add Entry');
    await waitFor(find.textContaining('Nothing is turned on'));
    expect(find.text('LAST PEE'), findsNothing);
    expect(find.text('New Entry'), findsNothing);
    expect(find.byType(EverySecond), findsNothing);
    await tap(find.byIcon(Icons.settings));
    await tap(settingRow('Turn on all'));
    expect(features.every(isOn), isTrue);
    await tap(settingRow('Pumping'));
    expect((await settings())['pumping'], 'archived');

    // A change from another phone shows here without reopening the page.
    await db.doc('families/$familyId').set({
      'settings': {'solids': 'archived'},
    }, SetOptions(merge: true));
    await tester.pumpAndSettle();
    expect(isOn('Solids'), isFalse);
    await tap(settingRow('Solids'));
    expect((await settings())['solids'], 'on');

    // The header shows only the time zone in use, and a search for others.
    await tap(find.byType(BackButton));
    await tap(find.byTooltip('Time zone'));
    expect(option('Eastern Time'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'east af');
    await tap(option('East Africa Time'));
    await waitFor(button('EAT'));
    await tap(find.byTooltip('Time zone'));
    expect(option('East Africa Time'), findsOneWidget);
    expect(option('Eastern Time'), findsNothing);
    // Each place is complete as soon as it shows.
    await tester.enterText(find.byType(TextField).last, 'new york');
    await tester.pump();
    expect(option('New York City, NY, United States'), findsOneWidget);
    expect(find.textContaining('Eastern Time, E'), findsWidgets);
    await tester.enterText(find.byType(TextField).last, 'EST');
    await tap(option('Eastern Time'));
    await waitFor(find.byTooltip('Time zone'));
    await tap(find.byIcon(Icons.settings));

    // Leaving the page in the middle of typing keeps what was typed.
    final name = find.descendant(
      of: settingRow('Name'),
      matching: find.byType(TextField),
    );
    await tap(name);
    await tester.enterText(name, 'Iris');
    await tap(find.byType(BackButton));
    await waitFor(find.text("Iris' Day"));
    await tapText('Data');
    await tapText('Week');
    await waitFor(stat('Number of sessions', '1'));
    await tap(find.byIcon(Icons.settings));
    await tapText('Sign out');

    await waitFor(find.text('Continue with Google'));
    await signInAs(second);
    await waitFor(find.text('Join your family'));
    await type('Invite Code', code.data!.toLowerCase());
    await tapText('Join');
    await waitFor(find.text("Iris' Day"));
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
    // The code let one person in, once.
    await type('Invite Code', code.data!);
    await tapText('Join');
    await waitFor(find.textContaining('already used'));
    // Confirming as someone else deletes nothing.
    emulatorEmail = first;
    await tap(find.byTooltip('Account'));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await waitFor(find.byType(SnackBar));
    expect(FirebaseAuth.instance.currentUser, isNotNull);
    emulatorEmail = second;
    await tap(find.byTooltip('Account'));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await waitFor(find.text('Continue with Google'));

    // A family left on another phone is looked up again.
    await signInAs(first);
    await waitFor(find.text("Iris' Day"));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseAuth.instance.signOut();
    await waitFor(find.text('Continue with Google'));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('family', [uid, 'families/left']);

    // The last parent deletes the account, and the data goes with it.
    await signInAs(first);
    await waitFor(find.text("Iris' Day"));
    expect((await entries.get()).docs.length, 6);
    await tap(find.byIcon(Icons.settings));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await waitUntilGone(find.text('Settings'));
    await waitFor(find.text('Continue with Google'));
    expect(FirebaseAuth.instance.currentUser, isNull);
  });
}
