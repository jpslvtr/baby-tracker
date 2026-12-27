# Burp Log: Track Baby's Day

A small web app for logging a baby's diapers, bottles, sleep and more. Each family runs its own copy on a free Firebase project and GitHub Pages, so your data stays in your own account.

## What it tracks

Always on:
- Diapers: time, pee, poo or mixed, optional notes
- Data tab: weekly cards, a daily list with filters and summaries, hours since the previous poo
- Graphs and a JSON export
- Edit and delete any entry, amounts in oz or ml

On by default (you can turn them off):
- Breast milk bottles
- Formula bottles, with a brand dropdown. The app saves the brand and writes it as the first line of the notes.

Optional:
- Sleep, with time awake and daytime sleep totals
- Solids
- Pumping, with projected next pump times
- Next feed times, projected from the last bottle
- Vitamin D, one checkbox per day
- Time zone switcher, for travel

Entries show up on every signed-in phone without refreshing. Only the Google accounts you list can sign in.

## Setup

You need Node.js 20 or newer, a Google account and a GitHub account.

### 1. Get the code

Create an empty public repository on GitHub, for example `baby-tracker`. GitHub Pages is free for public repositories, and your data and settings never go into it.

```bash
git clone https://github.com/jpslvtr/baby-tracker.git
```

```bash
cd baby-tracker && npm install
```

```bash
git remote set-url origin https://github.com/YOUR-USERNAME/baby-tracker.git
```

```bash
git push -u origin main
```

### 2. Create a Firebase project

In the [Firebase console](https://console.firebase.google.com):

1. Add a project. Google Analytics is not used, so you can turn it off.
2. Build > Firestore Database > Create database. Choose production mode and a location near you.
3. Build > Authentication > Get started > Sign-in method > Google > Enable.
4. Authentication > Settings > Authorized domains > Add domain: `YOUR-USERNAME.github.io`. If your GitHub Pages site uses a custom domain (like `yourname.com`), add that domain too, or sign-in will fail on the published site.
5. Project settings (gear icon) > General > Your apps > Web (`</>`). Register an app and skip Firebase Hosting. Leave this page open: setup asks for the `firebaseConfig` block it shows.

### 3. Run setup

```bash
npm run setup
```

It asks for the `firebaseConfig` block, the Google accounts that can sign in, the birth date, your time zone, oz or ml, and your repository name. Then it walks through the features: accept or change the defaults, choose whether to show next feed times, and pick any optional features.

### 4. Upload the access rules

```bash
npx firebase-tools@15 login
```

```bash
npm run deploy:firestore
```

This uploads rules that let only your listed accounts read or write, plus the indexes the app's queries need. The app can't load data until this is done. On a new project the indexes take a few minutes to build.

### 5. Try it

```bash
npm run dev
```

Open `http://localhost:5173/baby-tracker/` (use your repository name) and sign in.

### 6. Publish

```bash
npm run deploy
```

This saves your settings as an encrypted repository secret, and GitHub builds the site with them. Before the first time:

1. In your repository's Settings > Pages, set the source to GitHub Actions.
2. Install the [GitHub CLI](https://cli.github.com) and sign in with `gh auth login`.

After that, code changes publish when you push them to `main`. Run `npm run deploy` again when you change your settings. The site will be at `https://YOUR-USERNAME.github.io/baby-tracker/`. On a phone, open it and use Add to Home Screen.

## Changing settings later

Run setup again. It opens a menu with your current settings:

```bash
npm run setup
```

### Turn a feature on or off

You can turn on a feature you skipped during setup, or turn one off, at any time. Your entries are kept either way.

1. Choose `1` (Features). It lists every feature with its current state and a short description.
2. Type the feature's number, then `on`, `archived` or `off` (next feed times and the time zone switcher ask y or n). Features with settings, like sleep hours or the pump interval, ask for them next.
3. Press Enter to go back, then `s` to save.
4. Publish, since features are built into the site:

   ```bash
   npm run deploy
   ```

### Add or remove someone who can sign in

1. Choose `2` and enter the full list of Google accounts, separated by commas. Press Enter through the other questions to keep them.
2. Press `s` to save.
3. Upload the new access rules. You don't need to republish the site:

   ```bash
   npm run deploy:firestore
   ```

The same menu changes the birth date, time zone, units, title, footer and Firebase project. Run `npm run deploy` after changing any of them, and `npm run deploy:firestore` too if you switched Firebase projects.

### Feature states

Bottle, sleep, solids, pumping and Vitamin D features each have three states:

| State | Add Entry | Data, Graphs, JSON |
|---|---|---|
| on | shown | shown |
| archived | hidden | shown, with stats only for periods that have entries |
| off | hidden | hidden |

Use archived when you stop tracking something but want to keep its history, like when you stop pumping. Turning a feature off never deletes entries.

### Sleep hours

Sleep uses two hours of the day, set in setup (defaults 7am and 7pm):

- Sleep Time on Add Entry adds up today's sleep since the day start hour.
- Daily totals in Data and Graphs run from the night start hour the evening before to the night start hour that evening. Each night belongs to the day it ends on, so the days add up to the total for a longer range. Overlapping sleeps count once, and a sleep in progress counts up to now.

### Formula brands

Removing a brand from the list keeps it on old entries, so editing an old bottle won't change its brand. "Other" is always available and adds no line to the notes.

### Next feed and pump times

These show three projected times after the last bottle or pump, using the interval from setup. Once a feed or pump is overdue, the projections count from now.

## iOS app

The `app` folder has an iPhone app, written in Flutter, with the same tracking. It works in two ways:

- The accounts on your list, and anyone they invite in the app, see the website's entries. Changes show up on both. The app asks for its settings the first time, since it cannot read `tracker.config.json`.
- Anyone else can start their own family in the app and invite others with a code. Families cannot see each other or the website's data. This is off by default. Turn it on with setup option `5`, then run `npm run deploy:firestore`.

It also has widgets, on iOS 17 and later, that show the time since anything you track. To choose what one shows, touch and hold it and tap Edit Widget. On the Lock Screen, tap it while customizing.

- Home Screen: small shows one thing, and medium shows up to six.
- Lock Screen: the round one and the line above the clock show one thing, and the wide one shows up to three.

Widgets update when the app does, and check for other people's entries about every 30 minutes.

The app's Data tab has two views. Week scrolls through every day since birth, and Entries has the filters, totals and list. Settings has the day each week starts on, which applies to that phone only, and Export entries, which saves or sends a JSON file.

The time zone button in the app searches by city, state, country, zip code, abbreviation or GMT offset, and matches as you type. Each result shows its zone and the time there now. The places come with the app, so it works without a connection. Picking one changes the times on that phone only. `tools/zone-names.mjs` updates the zone names. `tools/places.mjs` updates the places, which come from [GeoNames](https://www.geonames.org) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

In the app, each feature is on or off, diapers included. Turning one off hides it from the Add tab and keeps past entries, like `archived` on the website.

To build your own copy you need a Mac with Xcode, [Flutter](https://docs.flutter.dev/get-started) and an Apple Developer account:

1. Change `com.park.babytracker` to your own bundle ID in `app/ios/Runner.xcodeproj`, both `.entitlements` files and `app/ios/Shared/TimeSinceStore.swift`. The widget's ID and app group are based on it.
2. In Firebase, add an iOS app with that bundle ID and save its `GoogleService-Info.plist` in `app/ios/Runner`.
3. Under Authentication > Sign-in method, turn on Google and Apple. For Apple, add a Sign in with Apple key from your developer account, which the app needs to delete accounts fully.
4. Create `app/ios/Flutter/Secrets.xcconfig`. The two Google values are in the plist:

   ```
   DEVELOPMENT_TEAM=YOUR-TEAM-ID
   GOOGLE_CLIENT_ID=the CLIENT_ID value
   GOOGLE_REVERSED_CLIENT_ID=the REVERSED_CLIENT_ID value
   ```

5. Run it:

   ```bash
   cd app && flutter run
   ```

Both files are gitignored.

## Your data

The data lives in your Firestore database:
- `entries`: one document per diaper, bottle, pump, solids or sleep entry
- `vitaminD`: one document per day
- `meta/lastChange`: updated on every change so other phones know to refresh
- `meta/settings`: the iOS app's settings for your family
- `families` and `users`: other families in the iOS app, if you allow them
- `invites` and `guests`: invite codes, and the people who joined your family with one. To remove someone, delete their document in `guests`. Its name is their user ID, which Firebase lists under Authentication. Delete any codes in `invites` too, since each unused one works for 7 days.

Your settings live in `tracker.config.json`, `firestore.rules` and `.firebaserc`. All three are gitignored.

The published site is public code, so anyone can read the settings built into it: the Firebase web config (normal for Firebase apps), the birth date, title, footer and feature choices. The list of who can sign in stays out of it, and only the accounts on that list can read your entries.

Firebase's free tier covers a family's use.

## Troubleshooting

- **"Sign-in isn't set up for ... yet"**: add the site's domain under Firebase Authentication > Settings > Authorized domains.
- **"... doesn't have access"**: add the account with setup option `2`, then `npm run deploy:firestore`.
- **"Failed to load"**: on a new project, wait a few minutes for the indexes to build. Otherwise check that `npm run deploy:firestore` ran for the right project.

## Getting updates

To pull in improvements from the original repository:

```bash
git pull https://github.com/jpslvtr/baby-tracker.git main
```

```bash
npm install && git push
```

Your settings are gitignored, so updates never overwrite them.

## Code

The app uses TypeScript and Vite without a framework. `src/main.ts` starts the app, `src/config-schema.ts` defines and checks `tracker.config.json`, and `tools/setup.mjs` is the setup script. `npm run build` type-checks and builds, and `npm test` runs the website's tests with `tools/example.config.json`.

`tools/rules.mjs` writes the access rules. `npm run test:rules` tests them on your computer, which needs Java.

The iOS app is in `app/lib`. Run `flutter test` there for its unit tests. The end-to-end test uses local Firebase emulators, with iOS app sign-ups turned on in setup. Start them in one terminal:

```bash
npx firebase-tools@15 emulators:start --only auth,firestore
```

Then run the test from `app` in another:

```bash
flutter test integration_test --dart-define=EMULATOR=true
```

Every pull request runs all of these tests on GitHub, and the widget tests in `app/ios/RunnerTests`.

## License

[MIT](LICENSE)
