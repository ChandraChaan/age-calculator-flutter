#!/usr/bin/env node
// Fills the LOCAL emulators with a test admin, a few installs and some feedback, so the owner
// console has something to show. Refuses to run against anything but the emulators.
//
//   firebase emulators:start --project demo-age-calculator      (in the repository root)
//   cd tools/admin && npm install && npm run seed
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
const projectId = 'demo-age-calculator';
for (const host of [process.env.FIREBASE_AUTH_EMULATOR_HOST, process.env.FIRESTORE_EMULATOR_HOST]) {
  if (!/^(127\.0\.0\.1|localhost):\d+$/.test(host)) {
    console.error(`Refusing to seed ${host}: this script is for the local emulators only.`);
    process.exit(1);
  }
}

initializeApp({ projectId });
const auth = getAuth();
const db = getFirestore();

const admin = { email: 'owner@example.test', password: 'emulator-only' };
const user = await auth.getUserByEmail(admin.email).catch(() => auth.createUser(admin));
await auth.setCustomUserClaims(user.uid, { admin: true });
const guest = { email: 'guest@example.test', password: 'emulator-only' };
await auth.getUserByEmail(guest.email).catch(() => auth.createUser(guest));

const day = 24 * 60 * 60 * 1000;
const ago = (days) => Timestamp.fromMillis(Date.now() - days * day);
// [first seen, last seen] in days ago, version, build, language.
const installs = [
  [0, 0, '1.4.1', 10, 'en'], [0, 0, '1.4.1', 10, 'hi'], [1, 0, '1.4.1', 10, 'en'], [3, 1, '1.4.1', 10, 'te'],
  [5, 5, '1.4.1', 10, 'en'], [9, 2, '1.4.0', 9, 'en'], [12, 0, '1.4.1', 10, 'hi'], [20, 20, '1.4.0', 9, 'en'],
  [45, 40, '1.3.1', 7, 'ta'], [60, 3, '1.4.1', 10, 'en'],
];
const batch = db.batch();
installs.forEach(([first, last, v, build, lang], i) => {
  batch.set(db.doc(`installs/seed-${i}`), { firstSeen: ago(first), lastSeen: ago(last), v, build, lang });
});
batch.set(db.doc('feedback/seed-1'), {
  uid: 'seed-0', at: ago(0), kind: 'idea', text: 'Please add a yearly summary of birthdays.', lang: 'en', v: '1.4.1', build: 10, done: false,
});
batch.set(db.doc('feedback/seed-2'), {
  uid: 'seed-3', at: ago(2), kind: 'problem', text: 'The widget shows yesterday until I open the app.', lang: 'te', v: '1.4.1', build: 10, done: false,
});
batch.set(db.doc('feedback/seed-3'), {
  uid: 'seed-5', at: ago(6), kind: 'praise', text: 'Simple and exact, thank you!', lang: 'en', v: '1.4.0', build: 9, done: true, note: 'Nice.',
});
batch.set(db.doc('config/app'), { minBuild: 0, latestBuild: 10 });
await batch.commit();
console.log(`Seeded. Admin: ${admin.email} / ${admin.password}. Not an admin: ${guest.email} / ${guest.password}.`);
