# Owner console and the optional backend

Modelled on Devalay's owner console, cut down to what an offline calculator needs. The backend is
**optional and off by default**: a build made without Firebase values has no backend code path at all and
behaves exactly as 1.4.1 does (the only visible change is a version line at the bottom of Settings).

Nothing described here is live. No Firebase project exists for this app, no rules are deployed and no
release has been made with a backend. The steps that need the owner are listed under
[Waiting on the owner](#waiting-on-the-owner).

## What a backend build does

| Where | What | When |
|---|---|---|
| Firestore `config/app` (read) | `minBuild`, `latestBuild`, optional `notice {id, title, body, link}` | Every app start. No account, nothing about the install is sent. Cached in preferences so a forced update still holds offline. |
| Firestore `installs/{uid}` | `firstSeen` (once), `lastSeen`, `v` (1.4.1), `build` (10), `lang` (en) | At most once per UTC day, **only after the user answers "Yes, share"** to the one-time question or turns on Settings → Share anonymous statistics. |
| Firestore `feedback/{auto}` | `uid`, `at`, `kind` (idea / problem / praise), `text` ≤ 2000, `lang`, `v`, `build`, `done` | When the user sends feedback from Settings → Send feedback. |

`uid` is a Firebase anonymous account made for the install the first time it reports or sends feedback.
It has no name, email or device id.

**Never sent:** events, titles, dates of birth, any date the user types, contacts, calendars, reminders,
widget contents, device model, advertising ID. The backend interface (`lib/services/app_backend.dart`) has
no method that takes any of them, the security rules refuse any field outside the lists above, and
`test/backend_rules_drift_test.dart` fails if backend code ever imports the event model or storage.

The user's controls, all in Settings → Feedback and statistics (shown only in a backend build):

- **Share anonymous statistics**: the switch. Off stops reporting.
- **Delete my statistics**: deletes the install record, the install's own feedback and the anonymous
  account, and turns sharing off.
- **Send feedback**.

Cards at the top of the Upcoming and Age tabs: the one-time statistics question, "Update available" (the
build is older than `latestBuild`) and the owner's announcement (until closed). A build older than
`minBuild` is covered by a full-screen "Update needed" page with a Google Play button; reminders and the
home screen widget keep working, and the saved events are untouched.

## The console

Settings → tap the version line **7 times** → Owner console (`lib/screens/admin/`). Sign in with Google.

- **Overview** (`lib/engine/admin_stats.dart`, unit-tested): installs counted, new today / 7 / 30 days,
  active today / 7 / 30 days, share that came back on a later day, new installs for the last 14 days,
  app-version and phone-language splits of installs active in the last 30 days. Reads up to 5000 install
  records per open (pull to refresh).
- **Feedback**: open / done / all, mark done, a private note, delete.
- **App**: the remote settings. *Oldest build allowed* (forced update), *Newest build on Google Play*
  ("Update available"), and one announcement with an optional `https://` link. Before raising the oldest
  build it shows how many counted active installs would be stopped and asks to confirm.

Only installs whose user agreed to share statistics are counted, so the numbers are lower than Play
Console's.

Not in this port (Devalay has them): Live presence, per-user pages, chat, and **push notifications**.
Push would need `firebase_messaging`, a `google-services.json` in the build, device tokens or topics, and
a Cloud Function on the Blaze plan for an admin-gated send. The announcement card covers "tell every user
something" without any of that; real push is a decision for later.

### Who is an admin

The hidden entry is only tidiness. Access is decided by `firestore.rules`: cross-install reads and the
`config/app` write are allowed only when the signed-in account has the custom claim `admin: true`, or a
document exists at `admins/{uid}`. No app can write either.

To grant (after the project exists and the rules are deployed):

1. On the phone, open the console and sign in with the owner's Google account. It shows **Not an admin**
   with the account id. Stay on that page: "Sign out and forget this account" deletes the account again
   (so a curious user's email is not kept).
2. On the Mac:
   ```bash
   gcloud auth application-default login          # once, as an owner of the Firebase project
   cd tools/admin && npm install
   node set-admin-claim.mjs --project <project-id> --email <owner's Google account>
   ```
   Or, in the Firebase console, add a Firestore document `admins/<that account id>` (any field).
3. Tap **Check again**. The app fetches a fresh token and opens the dashboard.

`--revoke` removes the claim and signs the account out everywhere; `--show` only reports. The project id
and the address are arguments on purpose: neither is stored in this repository.

If the oldest allowed build is ever set above what the owner's own phone runs, the console is behind the
"Update needed" page too. Lower `minBuild` in the Firebase console (Firestore → `config/app`).

## How the build is configured

No `google-services.json` and no Gradle plugin. Firebase starts from values compiled in with
`--dart-define-from-file`, the same way the AdMob unit id is supplied:

```bash
cp config/backend.example.json config/backend.json     # git-ignored; fill in the five values
flutter build appbundle --release \
  --dart-define-from-file=config/backend.json \
  --dart-define=ADMOB_BANNER_UNIT_ID=... \
  --android-project-arg=ADMOB_APP_ID=...
```

| Key | Where it comes from |
|---|---|
| `FIREBASE_API_KEY` | Android app's `google-services.json` → `api_key.current_key` |
| `FIREBASE_APP_ID` | `mobilesdk_app_id` |
| `FIREBASE_PROJECT_ID` | `project_id` |
| `FIREBASE_MESSAGING_SENDER_ID` | `project_number` |
| `GOOGLE_SERVER_CLIENT_ID` | the **Web client** OAuth id (`client_type: 3`), needed for Google sign-in |
| `STATS_DEFAULT_ON` | `false` (default): ask first. `true`: count installs that have not said no. See `docs/policy-drafts/DATA_SAFETY.md` before changing it. |

"Firebase configured" means the first three are non-empty (`BackendConfig.isConfigured`). Otherwise
`AgeCalculatorApp` creates no backend controller, Settings shows no feedback or statistics section, and
the console says "No backend in this build".

### What still changes in a build without the backend

The Firebase and Google sign-in libraries are compiled into every build, used or not:

- **Size:** the unsigned release bundle is 62.7 MB (1.4.1 was about 58 MB).
- **Permissions:** those libraries declare `USE_BIOMETRIC`, `USE_FINGERPRINT` and `READ_GSERVICES`.
  `android/app/build.gradle.kts` reads the dart-defines and, when the Firebase values are missing, merges
  `android/app/src/nobackend/AndroidManifest.xml`, which removes all three, so such a build asks for
  exactly what 1.4.1 asks for. A backend build keeps them (none shows a prompt; they come with Google
  sign-in and Firebase Authentication).
- **Build tooling:** the Kotlin Gradle plugin went from 2.2.20 to 2.3.20, because Firebase Authentication's
  Android library cannot be read by 2.2.
- **Settings:** a version line at the bottom (the way into the console).
- **iOS (not built, not shipped):** the Firebase pods need iOS 15 and the Xcode project targets 13.0, so
  an iOS build would need its deployment target raised first. Nothing was changed under `ios/`.

## Setting it up (owner)

1. Create a Firebase project for Age Calculator (Spark plan is enough; no Cloud Functions are used). Add
   an Android app with package `com.chandra.agecalculator`.
2. Firestore: create the database (asia-south1 suggested, as Devalay). Authentication: enable
   **Anonymous** and **Google**.
3. Register the SHA-1 of every signing certificate on the Android app (upload key, the Play app-signing
   key from Play Console → App integrity, and the debug key for local runs). Google sign-in fails without
   them.
4. Download `google-services.json` once, copy the five values into `config/backend.json`, and do not
   commit either file.
5. Deploy the rules, before any backend build reaches a phone:
   ```bash
   firebase deploy --only firestore:rules --project <project-id>
   ```
6. Build and install, grant the admin claim (above), publish the first `config/app` from the console's
   App tab (until then the app reads "no settings" and offers no update).
7. Publish the privacy policy and Data safety changes (`docs/policy-drafts/`) with the release.

## Tests

```bash
flutter analyze && flutter test                    # stats, settings parsing, controllers and screens against fakes
cd tools/admin && npm install && npm run test:rules   # firestore.rules on the Firestore emulator (Java 21+)
```

On this Mac the default `java` is 17; the emulator needs
`JAVA_HOME=/opt/homebrew/Cellar/openjdk/26.0.2.1/libexec/openjdk.jdk/Contents/Home`. CI runs the rules
tests in its own job.

## Trying it locally (emulators)

Nothing here touches a real project.

```bash
firebase emulators:start --only auth,firestore --project demo-age-calculator   # repository root; Java 21+
cd tools/admin && npm run seed                                # a test admin, ten installs, some feedback
```

Then either on an Android emulator:

```bash
flutter run --dart-define-from-file=config/backend.emulator.json
```

or, much lighter on memory, in a browser:

```bash
flutter build web --debug --dart-define-from-file=config/backend.emulator.json --dart-define=EMULATOR_HOST=127.0.0.1
python3 -m http.server 5599 --directory build/web --bind 127.0.0.1      # open http://127.0.0.1:5599/
```

A **debug** build with `USE_EMULATORS` talks to the emulators on `10.0.2.2` (override with `EMULATOR_HOST`,
`FIRESTORE_EMULATOR_PORT`, `AUTH_EMULATOR_PORT`), and the sign-in page then also offers an email sign-in for
the seeded test accounts (`owner@example.test` is an admin, `guest@example.test` is not; password
`emulator-only`). Release builds ignore `USE_EMULATORS`. An Android emulator needs cleartext to `10.0.2.2`,
which `android/app/src/debug/res/xml/network_security_config.xml` allows for debug builds only. The grant
script works against the Auth emulator too:
`FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 node set-admin-claim.mjs --project demo-age-calculator --email guest@example.test`.

### What has and has not been checked

- **Checked (2 Dec 2026), in the browser build against the Auth and Firestore emulators with the real
  rules:** nothing is written before "Yes, share"; the install record has exactly the five fields;
  feedback; the console's sign-in on its own Firebase app (the install keeps its anonymous id); "Not an
  admin" → grant script → Check again → dashboard; Overview numbers against the seeded data; feedback
  note and done; publishing settings; update and announcement cards; the "Update needed" page and its
  lifting; Delete my statistics (record, feedback and anonymous account gone); revoke; "Sign out and
  forget this account" (account gone).
- **Checked by build only:** the Android release bundle without Firebase values (R8, same permissions as
  1.4.1) and the Android debug APK with the emulator values.
- **Not checked:** a run on an Android phone or emulator, real Google sign-in (it needs a real project and
  SHA-1s), and Firebase starting on Android from dart-defines without `google-services.json` (Chat Media
  Cleaner uses the same approach and was checked on an emulator there). Do one real-phone pass after the
  project exists and before the release.

## Limits and cost

- Spark Firestore: 50k reads and 20k writes a day. Each app start is 1 read (`config/app`); a sharing
  install adds 1 read and 1 write a day; opening the console's Overview reads every install record (up to
  5000). Past roughly 40k daily app starts, cache the settings fetch (a few lines in
  `BackendController.start`) or move to Blaze.
- The API key in a build is public by design; the rules are what protect the data. Anyone can create
  anonymous accounts and write well-formed install records or feedback. If that is ever abused, add
  Firebase App Check (Play Integrity).
- Install records have no automatic expiry (a TTL policy needs Blaze).

## Waiting on the owner

None of these has been done.

1. **Accept the new data collection** (or decide the backend is not worth it for this app): today's policy
   says "no servers of its own and no analytics".
2. **Create the Firebase project** and the config values (steps 1–4 above).
3. **Deploy `firestore.rules`.**
4. **Grant the admin claim** to the owner's account with the script.
5. **Opt-in (as built) or on-by-default statistics** (`STATS_DEFAULT_ON`).
6. **Declare the owner console's Google sign-in in Data safety or not** (`docs/policy-drafts/DATA_SAFETY.md`).
7. **Publish the policy and Data safety changes, bump the version and release** a build made with
   `config/backend.json`.
8. **Push notifications**, if wanted later.
