# Burp Log: Track Baby's Day

An iPhone app for logging a baby's diapers, bottles, sleep and more. Entries show up on every parent's phone without refreshing. It is written in Flutter and keeps its data in Firebase.

## What it tracks

- Diapers: time, pee, poo or mixed, optional notes
- Breast milk and formula bottles, in oz or ml, with formula brands
- Sleep, with time awake and daily totals
- Solids
- Pumping, with projected next pump times
- Next feed times, projected from the last bottle
- Vitamin D, one checkbox per day

Each one is on or off in Settings. Turning one off hides it from the Add tab and keeps its past entries.

The Data tab has two views. Entries has the filters, totals and list, and Week scrolls through every day since birth. There are also graphs. Settings has the day each week starts on, which applies to that phone only, and Export entries, which saves or sends a JSON file.

Anyone who signs in can start a family and invite others with a code. Families cannot see each other's entries.

## Widgets

Widgets need iOS 17 or later, and show the time since anything you track. To choose what one shows, touch and hold it and tap Edit Widget. On the Lock Screen, tap it while customizing.

- Home Screen: small shows one thing, and medium shows up to six.
- Lock Screen: the round one and the line above the clock show one thing, and the wide one shows up to three.

Widgets update when the app does, and check for other people's entries about every 30 minutes.

## Time zones

The time zone button searches by city, state, country, zip code, abbreviation or GMT offset, and matches as you type. Each result shows its zone and the time there now. The places come with the app, so it works without a connection. Picking one changes the times on that phone only. `tools/zone-names.mjs` updates the zone names. `tools/places.mjs` updates the places, which come from [GeoNames](https://www.geonames.org) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## How totals are counted

- Sleep Time on the Add tab adds up today's sleep since the hour the day starts.
- Daily sleep totals run from the hour the night starts the evening before to that hour the same evening. Each night belongs to the day it ends on, so the days add up to the total for a longer range. Overlapping sleeps count once, and a sleep in progress counts up to now.
- Once a feed or pump is overdue, the next three times count from now.

Both hours are in Settings, and start at 7am and 7pm.

## Build your own copy

You need a Mac with Xcode, [Flutter](https://docs.flutter.dev/get-started), Node.js 20 or newer, a Google account and an Apple Developer account.

1. Get the code:

   ```bash
   git clone https://github.com/jpslvtr/baby-tracker.git && cd baby-tracker && npm install
   ```

2. Change `com.park.babytracker` to your own bundle ID in `app/ios/Runner.xcodeproj`, both `.entitlements` files and `app/ios/Shared/TimeSinceStore.swift`. The widget's ID and app group are based on it.
3. In the [Firebase console](https://console.firebase.google.com), add a project and create a Firestore database in production mode. Add an iOS app with your bundle ID and save its `GoogleService-Info.plist` in `app/ios/Runner`.
4. Under Authentication > Sign-in method, turn on Google and Apple. For Apple, add a Sign in with Apple key from your developer account, which the app needs to delete accounts fully.
5. Create `app/ios/Flutter/Secrets.xcconfig`. The two Google values are in the plist:

   ```
   DEVELOPMENT_TEAM=YOUR-TEAM-ID
   GOOGLE_CLIENT_ID=the CLIENT_ID value
   GOOGLE_REVERSED_CLIENT_ID=the REVERSED_CLIENT_ID value
   ```

6. Write the access rules, then upload them with the indexes that the app needs. On a new project the indexes take a few minutes to build.

   ```bash
   npm run rules
   ```

   ```bash
   npx firebase-tools@15 login
   ```

   ```bash
   npm run deploy:firestore -- --project YOUR-PROJECT-ID
   ```

7. Run it:

   ```bash
   cd app && flutter run
   ```

The plist, `Secrets.xcconfig` and `firestore.rules` are gitignored.

## Your data

The data lives in your Firestore database:
- `families`: one document per family, with its members and settings. Under each are its `entries` and its `vitaminD` days.
- `users`: which family each person is in
- `invites`: codes that have not been used. Each works once, for 7 days.

One family can also live at the top level of the database, in `entries`, `vitaminD` and `meta`. This is how the website that came before the app kept its data, and the code calls it the website's family. The accounts listed in `firestore.rules` open it, and so do the people they invite, who are in `guests`. To remove one of those people, delete their document in `guests`. Its name is their user ID, which Firebase lists under Authentication. Delete any codes in `invites` too, since each unused one works for 7 days. To change the listed accounts, edit `firestore.rules` and run `npm run deploy:firestore`.

Firebase's free tier covers a family's use.

## Code

The app is in `app/lib`, and its widgets are in `app/ios/TimeSinceWidget`. `tools/rules.mjs` has the access rules.

Every pull request runs all of these tests on GitHub:

- `flutter test`, from `app`, runs the unit tests.
- `npm run test:rules` tests the access rules on your computer. It needs Java, as does the next one.
- The tests in `app/integration_test` use the whole app, in a simulator, with local Firebase emulators. They need `owner@example.com` as a listed account: `npm run rules -- owner@example.com`. Start the emulators in one terminal:

  ```bash
  npx firebase-tools@15 emulators:start --only auth,firestore
  ```

  Then run the tests from `app` in another:

  ```bash
  flutter test integration_test --dart-define=EMULATOR=true
  ```

- `app/ios/RunnerTests` tests the widgets, in Xcode.

## License

[MIT](LICENSE)
