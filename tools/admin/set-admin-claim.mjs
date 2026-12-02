#!/usr/bin/env node
// Grants, revokes or shows the Age Calculator admin custom claim. Run by the owner only, on a
// trusted computer:
//
//   gcloud auth application-default login     # once, as an owner of the Firebase project
//   cd tools/admin && npm install
//   node set-admin-claim.mjs --project <project-id> --email <owner's Google account>            # grant
//   node set-admin-claim.mjs --project <project-id> --email <owner's Google account> --revoke   # revoke
//   node set-admin-claim.mjs --project <project-id> --email <owner's Google account> --show     # look only
//
// The account must have signed in once with Google from the app's owner console first (Settings,
// tap the version line seven times) and must still be on its "Not an admin" page: leaving that page
// with "Sign out and forget this account" removes the account again. After a grant, tap "Check
// again" there: the app asks for a fresh token.
//
// Neither the project nor the address is stored anywhere in this repository: both are arguments.
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const args = process.argv.slice(2);
const value = (flag) => {
  const at = args.indexOf(flag);
  const next = at < 0 ? undefined : args[at + 1];
  return next && !next.startsWith('--') ? next : undefined;
};
const email = value('--email');
const projectId = value('--project') ?? process.env.GCLOUD_PROJECT;
const revoke = args.includes('--revoke');
const show = args.includes('--show');
if (!email || !projectId || (revoke && show)) {
  console.error('Usage: node set-admin-claim.mjs --project <project-id> --email <address> [--revoke | --show]');
  process.exit(1);
}

// With FIREBASE_AUTH_EMULATOR_HOST set this talks to the local emulator and needs no credentials.
const onEmulator = Boolean(process.env.FIREBASE_AUTH_EMULATOR_HOST);
initializeApp(onEmulator ? { projectId } : { credential: applicationDefault(), projectId });
const auth = getAuth();

let user;
try {
  user = await auth.getUserByEmail(email);
} catch (error) {
  if (error.code !== 'auth/user-not-found') throw error;
  console.error(
    `No account for that address in ${projectId}. Sign in with it once on the app's owner console ` +
      '(Settings, tap the version line seven times), stay on the "Not an admin" page, then run this again.',
  );
  process.exit(2);
}

const claims = { ...(user.customClaims ?? {}) };
if (show) {
  console.log(`${user.uid} in ${projectId}: admin ${claims.admin === true ? 'yes' : 'no'}`);
  process.exit(0);
}
if (revoke) delete claims.admin;
else claims.admin = true;
await auth.setCustomUserClaims(user.uid, claims);
// A revoked admin loses access at once instead of when the current token runs out.
if (revoke) await auth.revokeRefreshTokens(user.uid);
console.log(`${revoke ? 'Revoked' : 'Granted'} admin for ${user.uid} in ${projectId}`);
