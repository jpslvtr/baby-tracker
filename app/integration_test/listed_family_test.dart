// The family at the top level of the database, whose accounts are listed in
// the access rules. Runs against the local Firebase emulators. See README.md.
import 'package:burp_log/main.dart' as app;
import 'package:burp_log/services/emulator_sign_in.dart';
import 'package:burp_log/widgets/controls.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a listed parent keeps the whole history', (tester) async {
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
    Future<void> signInAs(String email) async {
      emulatorEmail = email;
      await tapText('Continue with Google');
    }

    Finder stat(String label, String value) => find.descendant(
      of: find.widgetWithText(StatRow, label),
      matching: find.text(value),
    );

    tester.testTextInput.register();

    await app.main();
    await tester.pump();
    await FirebaseAuth.instance.signOut();
    await waitFor(find.text('Continue with Google'));
    await signInAs('owner@example.com');
    // No code to enter, since the family is already theirs.
    await waitFor(find.textContaining('Your past entries are here'));
    expect(find.text('Join your family'), findsNothing);

    // What years of tracking leave behind: things no longer tracked, a brand
    // no longer bought, and a bottle from before brands had their own field.
    final db = FirebaseFirestore.instance;
    final now = Timestamp.now();
    Map<String, dynamic> bottle(String type, num amount, String notes) => {
      'type': 'Feed',
      'subType': type,
      'startTime': now,
      'amount': amount,
      'unit': 'oz',
      'notes': notes,
    };
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final history = {
      'entries/milk': bottle('Breast Milk', 3, ''),
      'entries/formula': bottle('Formula', 4.5, 'Old Brand\nhalf asleep'),
      'entries/pump': {
        'type': 'Pump',
        'startTime': now,
        'amount': 2,
        'unit': 'oz',
        'notes': '',
      },
      'vitaminD/$today': {'given': true},
    };
    final batch = db.batch();
    history.forEach((path, data) => batch.set(db.doc(path), data));
    await batch.commit();
    await db.doc('meta/settings').set({
      'settings': {
        'babyName': 'Robin',
        'birthDate': today,
        'timeZone': 'America/New_York',
        'breastMilk': 'archived',
        'pumping': 'archived',
        'vitaminD': 'archived',
        'brands': ['New Brand'],
        'pastBrands': ['Old Brand'],
      },
    });

    await waitFor(find.text("Robin's Day"));
    expect(find.text('LAST PUMP'), findsNothing);
    await tapText('Data');
    await tapText('Week');
    await waitFor(stat('Total Milk Volume', '7.5 oz / 222 ml'));
    expect(find.text('Yes'), findsOneWidget);
    await tapText('Entries');
    await tester.dragUntilVisible(
      find.textContaining('Old Brand'),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );

    await tapText('Add Entry');
    await tap(find.byWidgetPredicate((widget) => widget is Select));
    await tapText('Diaper');
    await tap(find.widgetWithText(AppButton, 'Add Entry').last);
    await waitFor(find.text('Entry added successfully!'));
    final entries = db.collection('entries');
    expect((await entries.get()).docs.length, 4);

    // Someone joins with a code, sees the same entries, and leaves.
    await tap(find.byIcon(Icons.settings));
    expect(find.text('Leave this family'), findsNothing);
    await tapText('Invite a family member');
    await waitFor(find.byType(SelectableText));
    final code = tester.widget<SelectableText>(find.byType(SelectableText));
    await tapText('Copy and close');
    await tapText('Sign out');
    await signInAs('guest-${now.millisecondsSinceEpoch}@example.com');
    await waitFor(find.text('Join your family'));
    await tester.enterText(find.byType(TextField).first, code.data!);
    await tapText('Join');
    await waitFor(find.text("Robin's Day"));
    expect((await entries.get()).docs.length, 4);
    await tap(find.byIcon(Icons.settings));
    await tapText('Leave this family');
    await tap(find.widgetWithText(TextButton, 'Leave'));
    await waitFor(find.text('Join your family'));
    await expectLater(entries.get(), throwsA(isA<FirebaseException>()));
    await FirebaseAuth.instance.signOut();

    // Deleting a listed account keeps the family's entries.
    await signInAs('owner@example.com');
    await waitFor(find.text("Robin's Day"));
    await tap(find.byIcon(Icons.settings));
    await tapText('Delete account');
    await tap(find.widgetWithText(TextButton, 'Delete'));
    await waitFor(find.text('Continue with Google'));
    await signInAs('owner@example.com');
    await waitFor(find.text("Robin's Day"));
    expect((await entries.get()).docs.length, 4);
  });
}
