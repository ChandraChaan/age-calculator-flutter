# Play Console and policy changes for the backend release (draft)

Nothing here has been submitted. It applies only to a release **built with Firebase values**
(`config/backend.json`, see [../ADMIN.md](../ADMIN.md)). A build without them sends nothing new, and the
current policy and Data safety answers stay correct for it.

Do these in this order, on the day that release is submitted:

1. Publish [`privacy-policy.html`](privacy-policy.html) (set its Effective Date) to
   `chandrachaan.com/privacy-policy.html`, and copy it over `docs/privacy-policy.html` in this repository.
2. Update **Data safety** as below.
3. Submit the release.

## What the app sends that it did not send before

| What | When | Tied to |
|---|---|---|
| App version, build number, phone language code, first and last report time | At most once a day, **only after the user answers "Yes, share"** to the in-app question (or turns the switch on in Settings) | A random Firebase Authentication anonymous user id made for this install |
| Feedback text and its kind, with app version, build and language | Only when the user taps Send on the feedback screen | The same random id |
| Nothing (a download of `config/app`: minimum build, newest build, announcement) | Every app start | Nothing. No account is needed for this read |
| Google account email and name | Only when someone signs in on the hidden owner console | A Firebase Authentication user; removed for a non-admin when they leave the page |

Never sent: events, titles, dates of birth or any other date, contacts, calendars, reminders, the widget's
contents, device model, Android version, advertising ID, location.

## Data safety form

Keep everything already declared for AdMob. Add or change:

**Does your app collect or share any of the required user data types?** Yes (already Yes for ads).

**Is all of the user data collected by your app encrypted in transit?** Yes.

**Do you provide a way for users to request that their data is deleted?** Yes. In the app:
Settings → Delete my statistics. (No account is created by users, so the separate "account deletion" URL
requirement does not apply.)

| Data type | Collected | Shared | Processed ephemerally | Required or optional | Purposes |
|---|---|---|---|---|---|
| **App activity → App interactions** (the days the app was opened, app version) | Yes | No | No | Optional (users can choose) | Analytics |
| **App activity → Other user-generated content** (feedback text) | Yes | No | No | Optional | App functionality |
| **Device or other IDs** (already declared for AdMob: advertising ID) | Yes (unchanged) | Yes (unchanged, for ads) | No | add: the random Firebase install id is Optional | add **Analytics** to the existing Advertising purposes |

The phone language is a setting, not one of Play's data types; it is covered by "App interactions /
diagnostics" in spirit and is named in the privacy policy.

### One judgement call: the owner console's Google sign-in

The owner console is hidden (seven taps on the version line) and is useless to anyone but an admin, but
any user who finds it can sign in with Google, and Firebase Authentication then holds that account's
email address and name until they tap "Sign out and forget this account".

- **Strict reading (safest):** also declare **Personal info → Email address** and **Name**: collected,
  not shared, optional, purpose Account management. The store listing then shows "may collect: email".
- **Narrow reading:** do not declare it, because it is a developer tool that no user flow leads to and
  the account is removed on leaving. The privacy policy draft discloses it either way.

Chandra decides. If "email" on the listing is unacceptable and the strict reading is wanted, the
alternative is to ship user builds without the console entry and keep the console for a separate
owner-only build; that is a small code change, not done here.

## Other Play Console answers to re-check

- **Ads:** unchanged (Yes).
- **Advertising ID declaration:** unchanged. The statistics do not use the advertising ID.
- **Target audience / Families:** if the target audience includes children under 13, analytics tied to an
  identifier needs care even when anonymous. The opt-in question is the safe default; do not build with
  `STATS_DEFAULT_ON` for such an audience.
- **Store listing text:** nothing in the current listing promises "no internet" or "no data collected"
  that this session could see in the repository; check the live listing for wording like "no data leaves
  your phone" and soften it to "your events never leave your phone".
- **Permissions:** `INTERNET` and `ACCESS_NETWORK_STATE` were already added by ads. A backend build adds
  three install-time permissions that come with Google sign-in and Firebase Authentication and never show
  a prompt: `USE_BIOMETRIC`, `USE_FINGERPRINT` and `READ_GSERVICES`. Play may list "use biometric
  hardware" under the app's permissions. A build without the backend does not have them.

## In-app wording (already in the code)

- Question card (Upcoming and Age tabs, until answered): "Share anonymous statistics? Helps the developer
  see how many people use Age Calculator: the app version, your phone's language and the days the app was
  opened. Never your events, dates or contacts. You can change this in Settings." Buttons: No thanks /
  Yes, share.
- Feedback screen: "Only this message is sent, with the app version and your phone's language. Your events
  and dates are never sent. Please don't include personal details: the developer can't reply here."
- Settings privacy note (unchanged, still true): "Your events are stored locally on your device. The app
  does not use an account or sync your events online. …"

## Opt-in or on by default

The code ships **opt-in**: nothing is reported until the user says yes. That matches the current policy's
spirit, needs no consent banner in the EEA/UK, and is safe for any audience, but it will undercount: expect
the console to show a fraction of Play Console's installs.

Building with `"STATS_DEFAULT_ON": true` in `config/backend.json` counts every install that has not said
no (the question is not shown; the Settings switch starts on). That gives truer numbers, but an install id
stored on the phone for analytics without asking first needs consent under EU/UK ePrivacy rules, so it
should only be used together with a consent step or outside those regions. Chandra decides; the policy
draft above describes opt-in and would need its "Anonymous Statistics" section reworded for default-on.
