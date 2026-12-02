// Tests firestore.rules against the Firestore emulator:
//   cd tools/admin && npm install && npm run test:rules
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  addDoc, collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where,
} from 'firebase/firestore';

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-age-calculator',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const install = (uid) => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const claimAdmin = () => env.authenticatedContext('owner', { admin: true }).firestore();
const stranger = () => env.unauthenticatedContext().firestore();
const seed = (write) => env.withSecurityRulesDisabled((ctx) => write(ctx.firestore()));

const report = (extra = {}) => ({ lastSeen: serverTimestamp(), v: '1.4.1', build: 10, lang: 'en', ...extra });
const firstReport = (extra = {}) => report({ firstSeen: serverTimestamp(), ...extra });
const note = (uid, extra = {}) => ({
  uid, at: serverTimestamp(), kind: 'idea', text: 'More themes please', lang: 'en', v: '1.4.1', build: 10, done: false, ...extra,
});

describe('installs', () => {
  test('an install creates, refreshes, reads and deletes its own record', async () => {
    const db = install('a');
    await assertSucceeds(setDoc(doc(db, 'installs/a'), firstReport()));
    await assertSucceeds(updateDoc(doc(db, 'installs/a'), report({ build: 11 })));
    await assertSucceeds(getDoc(doc(db, 'installs/a')));
    await assertSucceeds(deleteDoc(doc(db, 'installs/a')));
  });

  test("an install can't touch or read another install's record, or list them", async () => {
    await seed((db) => setDoc(doc(db, 'installs/b'), firstReport()));
    const db = install('a');
    await assertFails(setDoc(doc(db, 'installs/b'), firstReport()));
    await assertFails(getDoc(doc(db, 'installs/b')));
    await assertFails(deleteDoc(doc(db, 'installs/b')));
    await assertFails(getDocs(collection(db, 'installs')));
  });

  test('nobody writes without an account', async () => {
    await assertFails(setDoc(doc(stranger(), 'installs/a'), firstReport()));
  });

  test('only the allowed fields fit: no event, date of birth or device detail can be stored', async () => {
    const db = install('a');
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ dob: '1990-01-01' })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ events: 12 })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ title: "Mum's birthday" })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ dev: 'Pixel 7' })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ adId: '38400000-8cf0-11bd-b23e-10b96e40000d' })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ lang: 'a-very-long-language-tag' })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ v: 'x'.repeat(17) })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ build: '10' })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ build: -1 })));
  });

  test('a record must carry every field', async () => {
    const db = install('a');
    await assertFails(setDoc(doc(db, 'installs/a'), { firstSeen: serverTimestamp(), lastSeen: serverTimestamp() }));
    await assertFails(setDoc(doc(db, 'installs/a'), report()));
  });

  test('times are the server time, and firstSeen never changes', async () => {
    const db = install('a');
    const old = new Date('2020-01-01T00:00:00Z');
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ firstSeen: old })));
    await assertFails(setDoc(doc(db, 'installs/a'), firstReport({ lastSeen: old })));
    await assertSucceeds(setDoc(doc(db, 'installs/a'), firstReport()));
    await assertFails(updateDoc(doc(db, 'installs/a'), report({ firstSeen: old })));
    await assertFails(updateDoc(doc(db, 'installs/a'), report({ firstSeen: serverTimestamp() })));
  });

  test('a refresh of a record that does not exist is refused, so the app creates it instead', async () => {
    await assertFails(updateDoc(doc(install('a'), 'installs/a'), report()));
  });

  test('an admin reads every install', async () => {
    await seed((db) => setDoc(doc(db, 'installs/b'), firstReport()));
    await assertSucceeds(getDocs(collection(claimAdmin(), 'installs')));
  });
});

describe('feedback', () => {
  test('an install sends feedback as itself', async () => {
    await assertSucceeds(addDoc(collection(install('a'), 'feedback'), note('a')));
  });

  test('feedback must be well formed', async () => {
    const col = collection(install('a'), 'feedback');
    await assertFails(addDoc(col, note('b')));
    await assertFails(addDoc(col, note('a', { text: '' })));
    await assertFails(addDoc(col, note('a', { text: 'x'.repeat(2001) })));
    await assertFails(addDoc(col, note('a', { kind: 'spam' })));
    await assertFails(addDoc(col, note('a', { done: true })));
    await assertFails(addDoc(col, note('a', { at: new Date('2020-01-01T00:00:00Z') })));
    await assertFails(addDoc(col, note('a', { events: ['Mum, 1 Jan 1960'] })));
    await assertFails(addDoc(collection(stranger(), 'feedback'), note('a')));
  });

  test('an install reads and deletes only its own feedback, and cannot change it', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'feedback/mine'), note('a'));
      await setDoc(doc(db, 'feedback/theirs'), note('b'));
    });
    const db = install('a');
    await assertSucceeds(getDocs(query(collection(db, 'feedback'), where('uid', '==', 'a'))));
    await assertFails(getDocs(collection(db, 'feedback')));
    await assertFails(getDoc(doc(db, 'feedback/theirs')));
    await assertFails(updateDoc(doc(db, 'feedback/mine'), { done: true }));
    await assertFails(deleteDoc(doc(db, 'feedback/theirs')));
    await assertSucceeds(deleteDoc(doc(db, 'feedback/mine')));
  });

  test('an admin reads everything, marks it done with a note, and deletes it', async () => {
    await seed((db) => setDoc(doc(db, 'feedback/one'), note('a')));
    const db = claimAdmin();
    await assertSucceeds(getDocs(collection(db, 'feedback')));
    await assertSucceeds(updateDoc(doc(db, 'feedback/one'), { done: true, note: 'Fixed in 1.4.2' }));
    await assertFails(updateDoc(doc(db, 'feedback/one'), { text: 'rewritten' }));
    await assertFails(updateDoc(doc(db, 'feedback/one'), { note: 'x'.repeat(501) }));
    await assertSucceeds(deleteDoc(doc(db, 'feedback/one')));
  });
});

describe('config', () => {
  test('anyone reads config/app, even without an account', async () => {
    await assertSucceeds(getDoc(doc(stranger(), 'config/app')));
    await assertFails(getDoc(doc(stranger(), 'config/other')));
  });

  test('only an admin writes it', async () => {
    const config = { minBuild: 0, latestBuild: 10 };
    await assertFails(setDoc(doc(install('a'), 'config/app'), config));
    await assertFails(setDoc(doc(stranger(), 'config/app'), config));
    await assertSucceeds(setDoc(doc(claimAdmin(), 'config/app'), config));
    await assertFails(setDoc(doc(claimAdmin(), 'config/other'), config));
    await assertFails(deleteDoc(doc(claimAdmin(), 'config/app')));
  });

  test('the settings must be well formed', async () => {
    const ref = doc(claimAdmin(), 'config/app');
    const notice = { id: '1', title: 'Hello', body: 'New version soon' };
    await assertSucceeds(setDoc(ref, { minBuild: 9, latestBuild: 10, notice }));
    await assertSucceeds(setDoc(ref, { minBuild: 0, latestBuild: 0 }));
    await assertSucceeds(setDoc(ref, { minBuild: 0, latestBuild: 10, notice: { ...notice, link: 'https://example.com/a' } }));
    // Blocking builds newer than the one on Google Play would lock everyone out.
    await assertFails(setDoc(ref, { minBuild: 11, latestBuild: 10 }));
    await assertFails(setDoc(ref, { minBuild: -1, latestBuild: 10 }));
    await assertFails(setDoc(ref, { minBuild: 0 }));
    await assertFails(setDoc(ref, { minBuild: 0, latestBuild: 10, extra: true }));
    await assertFails(setDoc(ref, { minBuild: 0, latestBuild: 10, notice: { ...notice, title: '' } }));
    await assertFails(setDoc(ref, { minBuild: 0, latestBuild: 10, notice: { id: '1', title: 'No body' } }));
    await assertFails(setDoc(ref, { minBuild: 0, latestBuild: 10, notice: { ...notice, link: 'http://example.com' } }));
    await assertFails(setDoc(ref, { minBuild: 0, latestBuild: 10, notice: { ...notice, link: 'intent://evil' } }));
  });
});

describe('admins', () => {
  test('a record in admins/ makes an account an admin, without the claim', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'admins/listed'), { since: 'today' });
      await setDoc(doc(db, 'installs/b'), firstReport());
    });
    const listed = env.authenticatedContext('listed').firestore();
    await assertSucceeds(getDocs(collection(listed, 'installs')));
    await assertSucceeds(setDoc(doc(listed, 'config/app'), { minBuild: 0, latestBuild: 10 }));
  });

  test('a signed-in Google account without claim or record gets nothing', async () => {
    const google = env.authenticatedContext('someone', { email: 'someone@gmail.com' }).firestore();
    await assertFails(getDocs(collection(google, 'installs')));
    await assertFails(getDocs(collection(google, 'feedback')));
    await assertFails(setDoc(doc(google, 'config/app'), { minBuild: 0, latestBuild: 10 }));
  });

  test("a claim of admin: 'true' (not the boolean) is not enough", async () => {
    const fake = env.authenticatedContext('someone', { admin: 'true' }).firestore();
    await assertFails(getDocs(collection(fake, 'installs')));
  });

  test('nobody can make themselves an admin, and an account sees only its own record', async () => {
    await seed((db) => setDoc(doc(db, 'admins/listed'), { since: 'today' }));
    await assertFails(setDoc(doc(install('a'), 'admins/a'), { yes: true }));
    await assertFails(setDoc(doc(claimAdmin(), 'admins/friend'), { yes: true }));
    await assertFails(getDoc(doc(install('a'), 'admins/listed')));
    await assertSucceeds(getDoc(doc(env.authenticatedContext('listed').firestore(), 'admins/listed')));
  });

  test('everything else is closed', async () => {
    await assertFails(getDoc(doc(claimAdmin(), 'secrets/one')));
    await assertFails(setDoc(doc(claimAdmin(), 'secrets/one'), { a: 1 }));
  });
});
