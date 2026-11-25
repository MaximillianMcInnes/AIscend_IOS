// Firestore security rules tests. Run with `npm test` (starts the emulators).
// Each block proves a legitimate app flow still works and the matching abuse
// (anonymous, cross-user, protected-field) is rejected.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import { ALICE, BOB, aliceToken, bobToken, makeEnv } from './helpers.js';

const ts = () => firebase.firestore.FieldValue.serverTimestamp();
const inc = (n) => firebase.firestore.FieldValue.increment(n);

let env;
const alice = () => env.authenticatedContext(ALICE, aliceToken).firestore();
const bob = () => env.authenticatedContext(BOB, bobToken).firestore();
const anon = () => env.unauthenticatedContext().firestore();

async function seed(path, data) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await ctx.firestore().doc(path).set(data);
  });
}

before(async () => { env = await makeEnv(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

describe('Users/{uid} account document', () => {
  const freeUser = {
    uid: ALICE, ownerUid: ALICE, email: 'alice@example.com', email_lower: 'alice@example.com',
    subscription: 'Free', plan: 'free', tier: 'free'
  };

  it('owner can create a free account document (AuthSessionStore flow)', async () => {
    await assertSucceeds(alice().doc(`Users/${ALICE}`).set({ ...freeUser, createdAt: ts(), updatedAt: ts() }));
  });

  it('owner cannot create a Paid account document', async () => {
    await assertFails(alice().doc(`Users/${ALICE}`).set({ ...freeUser, subscription: 'Paid' }));
  });

  it('owner cannot seed more than the free chat allowance at creation', async () => {
    await assertFails(alice().doc(`Users/${ALICE}`).set({ ...freeUser, monthlyChatsLeft: 999 }));
    await assertSucceeds(alice().doc(`Users/${ALICE}`).set({ ...freeUser, monthlyChatsLeft: 1 }));
  });

  it('owner cannot create a document for another uid', async () => {
    await assertFails(bob().doc(`Users/${ALICE}`).set(freeUser));
  });

  it('anonymous users cannot read or write account documents', async () => {
    await seed(`Users/${ALICE}`, freeUser);
    await assertFails(anon().doc(`Users/${ALICE}`).get());
    await assertFails(anon().doc(`Users/${ALICE}`).set(freeUser));
  });

  it('another signed-in user cannot read or update the document', async () => {
    await seed(`Users/${ALICE}`, freeUser);
    await assertFails(bob().doc(`Users/${ALICE}`).get());
    await assertFails(bob().doc(`Users/${ALICE}`).update({ gender: 'male' }));
  });

  it('owner can update ordinary profile fields (consent, preview, gender)', async () => {
    await seed(`Users/${ALICE}`, freeUser);
    await assertSucceeds(alice().doc(`Users/${ALICE}`).set({
      faceDataConsentAt: new Date(), faceDataConsentVersion: 'v', faceDataConsentSource: 'ios_scan_capture'
    }, { merge: true }));
    await assertSucceeds(alice().doc(`Users/${ALICE}`).update({
      bestVersionPreview: { imageURL: 'x' }, bestVersionPreviewUpdatedAt: ts(), updatedAt: ts(), gender: 'female'
    }));
  });

  for (const [field, value] of [
    ['subscription', 'Paid'],
    ['isPremium', true],
    ['premiumUntil', new Date(Date.now() + 86400000)],
    ['lifetimePremium', true],
    ['entitlements', { premium: true }],
    ['apple', { originalTransactionId: '1' }],
    ['billing', { status: 'active' }],
    ['subscriptionSource', 'apple'],
    ['stripeSubscriptionId', 'sub_123'],
    ['scansLeft', 100],
    ['monthlyChatsLeft', 999],
    ['role', 'admin'],
    ['isAdmin', true],
    ['referralsCount', 50],
    // Aliases the scan backend / app read as premium or quota.
    ['entitlement', 'premium'],
    ['ScansLeft', 100],
    ['MonthlyChatsLeft', 999],
    ['remainingChats', 999],
    ['planType', 'pro']
  ]) {
    it(`owner cannot set server-owned field ${field}`, async () => {
      await seed(`Users/${ALICE}`, freeUser);
      await assertFails(alice().doc(`Users/${ALICE}`).set({ [field]: value }, { merge: true }));
    });
  }

  it('owner cannot remove a server-owned field', async () => {
    await seed(`Users/${ALICE}`, { ...freeUser, monthlyChatsLeft: 0, apple: { expiresDate: 1 } });
    await assertFails(alice().doc(`Users/${ALICE}`).update({ monthlyChatsLeft: firebase.firestore.FieldValue.delete() }));
  });

  it('owner cannot change ownerUid or email', async () => {
    await seed(`Users/${ALICE}`, freeUser);
    await assertFails(alice().doc(`Users/${ALICE}`).update({ ownerUid: BOB }));
    await assertFails(alice().doc(`Users/${ALICE}`).update({ email: 'other@example.com' }));
  });

  it('clients can never delete the account document (Admin SDK deletion only)', async () => {
    await seed(`Users/${ALICE}`, freeUser);
    await assertFails(alice().doc(`Users/${ALICE}`).delete());
  });
});

describe('private per-user subcollections', () => {
  const paths = [
    `Users/${ALICE}/daily/today`,
    `Users/${ALICE}/hydrationLogs/a`,
    `Users/${ALICE}/dailyPhotos/2026-10-06`,
    `Users/${ALICE}/profile/style`,
    `users/${ALICE}/protocols/p1`,
    `users/${ALICE}/bloodwork_results/r1`
  ];
  for (const p of paths) {
    it(`${p}: owner read/write, other user and anonymous denied`, async () => {
      await assertSucceeds(alice().doc(p).set({ value: 1 }));
      await assertSucceeds(alice().doc(p).get());
      await assertFails(bob().doc(p).get());
      await assertFails(bob().doc(p).set({ value: 2 }));
      await assertFails(anon().doc(p).get());
    });
  }

  it('Skin Labs scans: owner writes a valid scan, cross-user denied', async () => {
    const scan = {
      scanID: 's1', userUID: ALICE, ownerUid: ALICE, schemaVersion: 1,
      createdAt: new Date(), updatedAt: new Date(), metrics: [], faceRegionResults: [],
      warnings: [], modelVersions: {}
    };
    await assertSucceeds(alice().doc(`Users/${ALICE}/skinScans/s1`).set(scan));
    await assertFails(bob().doc(`Users/${ALICE}/skinScans/s1`).get());
    await assertFails(bob().doc(`Users/${BOB}/skinScans/s1`).set(scan));
    await assertFails(alice().doc(`Users/${ALICE}/skinScans/s2`).set({ ...scan, scanID: 's2', isPremium: true }));
  });

  it('localBackups: owner writes known stores as bytes only', async () => {
    const payload = firebase.firestore.Blob.fromUint8Array(new Uint8Array([123, 125]));
    const backup = { payload, schemaVersion: 1, updatedAt: ts() };
    const path = `Users/${ALICE}/localBackups/sleepLog`;
    await assertSucceeds(alice().doc(path).set(backup));
    await assertSucceeds(alice().doc(path).get());
    await assertSucceeds(alice().doc(path).delete());
    await assertFails(bob().doc(path).get());
    await assertFails(bob().doc(`Users/${ALICE}/localBackups/careRoutine`).set(backup));
    await assertFails(alice().doc(`Users/${ALICE}/localBackups/other`).set(backup));
    await assertFails(alice().doc(path).set({ ...backup, payload: 'text' }));
    await assertFails(alice().doc(path).set({ ...backup, extra: true }));
  });

  it('ratingsProfile in private is server authoritative', async () => {
    await assertFails(alice().doc(`Users/${ALICE}/private/ratingsProfile`).set({ elo: 5000 }));
    await assertSucceeds(alice().doc(`Users/${ALICE}/private/other`).set({ a: 1 }));
  });
});

describe('Scans and Routines', () => {
  const scan = (owner) => ({
    id: 'scan1', ownerUid: owner, recordType: 'scan', createdAt: new Date(), updatedAt: new Date(), jsonData: {}
  });

  it('owner can archive a scan; other users cannot read it even with the ID', async () => {
    await assertSucceeds(alice().doc('Scans/scan1').set(scan(ALICE)));
    await assertSucceeds(alice().doc('Scans/scan1').get());
    await assertFails(bob().doc('Scans/scan1').get());
    await assertFails(anon().doc('Scans/scan1').get());
  });

  it('a user cannot create a scan owned by someone else or steal ownership', async () => {
    await assertFails(bob().doc('Scans/scan2').set({ ...scan(ALICE), id: 'scan2' }));
    await seed('Scans/scan1', scan(ALICE));
    await assertFails(bob().doc('Scans/scan1').set(scan(BOB)));
  });

  it('owner listing query on Scans is limited to their own documents', async () => {
    await seed('Scans/a', { ...scan(ALICE), id: 'a' });
    await seed('Scans/b', { ...scan(BOB), id: 'b' });
    await assertSucceeds(alice().collection('Scans').where('ownerUid', '==', ALICE).get());
    await assertFails(alice().collection('Scans').get());
  });

  it('Routines: owner can create and complete a routine day; cross-user denied', async () => {
    await assertSucceeds(alice().doc(`Routines/${ALICE}`).set({ uid: ALICE, ownerUid: ALICE, isActive: true, updatedAt: ts() }));
    await assertSucceeds(alice().doc(`Routines/${ALICE}/routineDays/2026-10-06`).set({
      dateKey: '2026-10-06', userId: ALICE, ownerUid: ALICE, completions: {}, updatedAt: ts()
    }));
    await assertFails(bob().doc(`Routines/${ALICE}`).get());
    await assertFails(bob().doc(`Routines/${ALICE}/routineDays/2026-10-06`).get());
    await assertFails(bob().doc(`Routines/${ALICE}/routineTasks/t1`).set({ ownerUid: BOB }));
  });

  it('Routines: glow plan is owner-only and shape-checked', async () => {
    const plan = {
      userId: ALICE, ownerUid: ALICE, revision: 3, mode: 'personalised', schemaVersion: 1,
      planJson: '{"actions":[]}', preferencesJson: '{}', clientUpdatedAt: ts(), updatedAt: ts()
    };
    await assertSucceeds(alice().doc(`Routines/${ALICE}/glowPlan/current`).set(plan));
    await assertFails(alice().doc(`Routines/${ALICE}/glowPlan/current`).set({ ...plan, revision: 2 }));
    await assertSucceeds(alice().doc(`Routines/${ALICE}/glowPlan/current`).get());
    await assertFails(bob().doc(`Routines/${ALICE}/glowPlan/current`).get());
    await assertFails(bob().doc(`Routines/${ALICE}/glowPlan/current`).set({ ...plan, userId: BOB, ownerUid: BOB }));
    await assertFails(anon().doc(`Routines/${ALICE}/glowPlan/current`).get());
    await assertFails(alice().doc(`Routines/${ALICE}/glowPlan/other`).set(plan));
    await assertFails(alice().doc(`Routines/${ALICE}/glowPlan/current`).set({ ...plan, isPremium: true }));
    await assertFails(alice().doc(`Routines/${ALICE}/glowPlan/current`).set({ ...plan, mode: 'paid' }));
  });
});

describe('ReferralDirectory', () => {
  beforeEach(async () => {
    await seed('ReferralDirectory/ALICE1', { ownerUid: ALICE, code: 'ALICE1', email_lower: 'alice@example.com' });
    await seed('ReferralDirectory/BOB1', { ownerUid: BOB, code: 'BOB1', email_lower: 'bob@example.com' });
  });

  it('a code can be resolved by exact lookup', async () => {
    await assertSucceeds(anon().doc('ReferralDirectory/ALICE1').get());
  });

  it('nobody can enumerate the directory (emails)', async () => {
    await assertFails(anon().collection('ReferralDirectory').get());
    await assertFails(bob().collection('ReferralDirectory').get());
  });

  it('an owner can query their own codes', async () => {
    await assertSucceeds(alice().collection('ReferralDirectory').where('ownerUid', '==', ALICE).get());
  });

  it('new codes cannot store an email in the publicly gettable doc', async () => {
    await assertFails(alice().doc('ReferralDirectory/ALICE2').set({ ownerUid: ALICE, code: 'ALICE2', email_lower: 'alice@example.com' }));
    await assertSucceeds(alice().doc('ReferralDirectory/ALICE2').set({ ownerUid: ALICE, code: 'ALICE2', displayName: 'Alice' }));
  });
});

describe('CHATBOT_CHATS', () => {
  const chat = (uid, email) => ({
    ownerUid: uid, ownerUID: uid, email, ownerEmail: email, email_lower: email,
    title: 't', json: '[]', messageCount: 0, userMessageCount: 0, createdAt: ts(), updatedAt: ts()
  });

  it('owner can save and reload their chat (AIscendChatRepository.save flow)', async () => {
    await assertSucceeds(alice().doc('CHATBOT_CHATS/c1').set(chat(ALICE, 'alice@example.com'), { merge: true }));
    await assertSucceeds(alice().collection('CHATBOT_CHATS').where('ownerUid', '==', ALICE).get());
    await assertSucceeds(alice().doc('CHATBOT_CHATS/c1').set({ title: 'renamed', updatedAt: ts() }, { merge: true }));
  });

  it('a user cannot plant a chat in someone else\'s history', async () => {
    await assertFails(bob().doc('CHATBOT_CHATS/x1').set(chat(ALICE, 'alice@example.com')));
    await assertFails(bob().doc('CHATBOT_CHATS/x2').set(chat(BOB, 'alice@example.com')));
    await assertFails(bob().doc('CHATBOT_CHATS/x3').set({ ...chat(BOB, 'bob@example.com'), participantUids: [BOB, ALICE] }));
    await assertFails(bob().doc('CHATBOT_CHATS/x4').set({ ...chat(BOB, 'bob@example.com'), ownerUID: ALICE }));
  });

  it('legacy email-only chats load by an email list query (verified email only)', async () => {
    await seed('CHATBOT_CHATS/old', { email: 'alice@example.com', json: '[]' });
    const verified = env.authenticatedContext(ALICE, { email: 'alice@example.com', email_verified: true }).firestore();
    await assertSucceeds(verified.collection('CHATBOT_CHATS').where('email', '==', 'alice@example.com').get());
    await assertFails(bob().collection('CHATBOT_CHATS').where('email', '==', 'alice@example.com').get());
  });

  it('other users cannot read, edit or delete a chat', async () => {
    await seed('CHATBOT_CHATS/c1', { ownerUid: ALICE, email: 'alice@example.com', json: '[]' });
    await assertFails(bob().doc('CHATBOT_CHATS/c1').get());
    await assertFails(bob().doc('CHATBOT_CHATS/c1').set({ title: 'x' }, { merge: true }));
    await assertFails(bob().doc('CHATBOT_CHATS/c1').delete());
  });
});

describe('Ratings public profiles, reports and blocks', () => {
  const activation = (uid, photoId) => ({
    userId: uid, activePhotoId: photoId, activePhotoStoragePath: `ratings/${uid}/${photoId}.jpg`,
    activePhotoURL: `https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/ratings%2F${uid}%2F${photoId}.jpg?alt=media&token=t`, activePhotoContentHash: 'h',
    photoValidationStatus: 'valid', photoValidation: {}, photoUpdatedAt: ts(),
    nextPhotoChangeAt: new Date(Date.now() + 86400000), eligibleForRatings: true, isActive: true,
    updatedAt: ts(), elo: 1000, league: 'silver', comparisonsReceivedCount: 0, receivedRatingCount: 0,
    winsCount: 0, lossesCount: 0, wins: 0, losses: 0, ratingsGivenCount: 0, weeklyPeriodId: '2026-W41',
    weeklyWins: 0, weeklyLosses: 0, weeklyEloChange: 0
  });

  it('cooldown probe creates a private profile, then activation makes it votable', async () => {
    await assertSucceeds(alice().doc(`ratingsProfiles/${ALICE}`).set({ userId: ALICE, cooldownCheckedAt: ts() }, { merge: true }));
    await assertSucceeds(alice().doc(`ratingsProfiles/${ALICE}`).set(activation(ALICE, 'p1'), { merge: true }));
  });

  it('a first vote can create the rater profile with ratingsGivenCount 1', async () => {
    await assertSucceeds(alice().doc(`ratingsProfiles/${ALICE}`).set({
      userId: ALICE, ratingsGivenCount: inc(1), lastRatingGivenComparisonId: 'c1', lastRatingGivenAt: ts(), updatedAt: ts()
    }, { merge: true }));
  });

  it('a profile cannot be created already public, with counters, or for another user', async () => {
    await assertFails(alice().doc(`ratingsProfiles/${ALICE}`).set(activation(ALICE, 'p1')));
    await assertFails(alice().doc(`ratingsProfiles/${ALICE}`).set({ userId: ALICE, winsCount: 999 }));
    await assertFails(bob().doc(`ratingsProfiles/${ALICE}`).set({ userId: ALICE }));
  });

  it('activation must point at the owner\'s own Storage photo', async () => {
    await seed(`ratingsProfiles/${ALICE}`, { userId: ALICE });
    await assertFails(alice().doc(`ratingsProfiles/${ALICE}`).set({ ...activation(ALICE, 'p1'), activePhotoURL: 'https://attacker.example/x.jpg' }));
    await assertFails(alice().doc(`ratingsProfiles/${ALICE}`).set({ ...activation(ALICE, 'p1'), activePhotoStoragePath: `ratings/${BOB}/p1.jpg` }));
  });

  it('a vote\'s winner/loser must match the side picked', async () => {
    for (const uid of [BOB, 'carol-uid']) {
      await seed(`ratingsProfiles/${uid}`, { userId: uid, eligibleForRatings: true, isActive: true, activePhotoId: `p-${uid}` });
    }
    const vote = (extra) => ({
      comparisonId: 'c1', raterUserId: ALICE, leftUserId: BOB, rightUserId: 'carol-uid',
      leftPhotoId: `p-${BOB}`, rightPhotoId: 'p-carol-uid', selectedUserId: BOB, selectedSide: 'left',
      responseDurationMilliseconds: 900, status: 'accepted', affectedElo: true, abuseFlags: [], ...extra
    });
    await assertFails(alice().doc('ratingsComparisons/c1').set(vote({ winnerUserId: 'carol-uid', loserUserId: BOB })));
    await assertFails(alice().doc('ratingsComparisons/c1').set(vote({ winnerUserId: BOB, loserUserId: 'mallory' })));
    await assertSucceeds(alice().doc('ratingsComparisons/c1').set(vote({ winnerUserId: BOB, loserUserId: 'carol-uid' })));
  });

  it('owner cannot clear a moderation hold or re-enable a held profile', async () => {
    await seed(`ratingsProfiles/${ALICE}`, { userId: ALICE, moderationHold: true, eligibleForRatings: false, isActive: false });
    await assertFails(alice().doc(`ratingsProfiles/${ALICE}`).update({ moderationHold: false }));
    await assertFails(alice().doc(`ratingsProfiles/${ALICE}`).update({ eligibleForRatings: true, isActive: true, updatedAt: ts() }));
    await assertSucceeds(alice().doc(`ratingsProfiles/${ALICE}`).update({ cooldownCheckedAt: ts() }));
  });

  it('owner cannot set moderation fields on an unheld profile', async () => {
    await seed(`ratingsProfiles/${ALICE}`, { userId: ALICE });
    await assertFails(alice().doc(`ratingsProfiles/${ALICE}`).update({ reportCount: 0 }));
  });

  it('only eligible, active profiles are visible to other voters', async () => {
    await seed(`ratingsProfiles/${ALICE}`, { userId: ALICE, eligibleForRatings: true, isActive: true });
    await seed(`ratingsProfiles/${BOB}`, { userId: BOB, eligibleForRatings: false, isActive: true });
    await assertSucceeds(bob().doc(`ratingsProfiles/${ALICE}`).get());
    await assertFails(alice().doc(`ratingsProfiles/${BOB}`).get());
    await assertFails(anon().doc(`ratingsProfiles/${ALICE}`).get());
  });

  it('a voter can report a photo once; reports are not readable by clients', async () => {
    const report = {
      reporterUserId: BOB, reportedUserId: ALICE, reportedPhotoId: 'p1', reason: 'nudity_or_sexual',
      status: 'open', createdAt: ts()
    };
    await assertSucceeds(bob().doc(`ratingsPhotoReports/${BOB}_p1`).set(report));
    await assertFails(bob().doc(`ratingsPhotoReports/${BOB}_p1`).get());
    await assertFails(bob().doc(`ratingsPhotoReports/${BOB}_p1`).set({ ...report, reason: 'spam' }));
    await assertFails(alice().doc(`ratingsPhotoReports/${BOB}_p1`).get());
  });

  it('reports cannot be spoofed, self-filed, or carry unknown reasons', async () => {
    const base = { reportedUserId: ALICE, reportedPhotoId: 'p2', reason: 'spam', status: 'open', createdAt: ts() };
    await assertFails(bob().doc(`ratingsPhotoReports/${ALICE}_p2`).set({ ...base, reporterUserId: ALICE }));
    await assertFails(alice().doc(`ratingsPhotoReports/${ALICE}_p2`).set({ ...base, reporterUserId: ALICE }));
    await assertFails(bob().doc(`ratingsPhotoReports/${BOB}_p2`).set({ ...base, reporterUserId: BOB, reason: 'boring' }));
    await assertFails(bob().doc(`ratingsPhotoReports/${BOB}_p2`).set({ ...base, reporterUserId: BOB, status: 'resolved' }));
    await assertFails(anon().doc(`ratingsPhotoReports/x_p2`).set({ ...base, reporterUserId: 'x' }));
  });

  it('blocks are private to the blocker', async () => {
    await assertSucceeds(bob().doc(`ratingsProfiles/${BOB}/blockedUsers/${ALICE}`).set({
      blockedUserId: ALICE, createdAt: ts(), reason: 'reported'
    }));
    await assertSucceeds(bob().collection(`ratingsProfiles/${BOB}/blockedUsers`).get());
    await assertFails(alice().collection(`ratingsProfiles/${BOB}/blockedUsers`).get());
    await assertFails(alice().doc(`ratingsProfiles/${BOB}/blockedUsers/${ALICE}`).delete());
    await assertFails(bob().doc(`ratingsProfiles/${BOB}/blockedUsers/${BOB}`).set({ blockedUserId: BOB, createdAt: ts() }));
    await assertSucceeds(bob().doc(`ratingsProfiles/${BOB}/blockedUsers/${ALICE}`).delete());
  });
});

describe('accountDeletionRequests', () => {
  const request = () => ({
    userId: ALICE, email: 'alice@example.com', status: 'pending', source: 'ios_profile',
    requestedAt: ts(), appVersion: '1.2.2'
  });

  it('owner can file and re-file (retry) a pending deletion request', async () => {
    await assertSucceeds(alice().doc(`accountDeletionRequests/${ALICE}`).set(request(), { merge: true }));
    await assertSucceeds(alice().doc(`accountDeletionRequests/${ALICE}`).set(request(), { merge: true }));
    await assertSucceeds(alice().doc(`accountDeletionRequests/${ALICE}`).get());
  });

  it('owner cannot mark a request processed, delete it, or add fields', async () => {
    await seed(`accountDeletionRequests/${ALICE}`, { userId: ALICE, status: 'processing' });
    await assertFails(alice().doc(`accountDeletionRequests/${ALICE}`).set({ status: 'completed' }, { merge: true }));
    await assertFails(alice().doc(`accountDeletionRequests/${ALICE}`).delete());
    await assertFails(alice().doc(`accountDeletionRequests/${ALICE}`).set({ ...request(), completedAt: ts() }, { merge: true }));
  });

  it('a request cannot name another user\'s email (worker deletes email-keyed data)', async () => {
    await assertFails(alice().doc(`accountDeletionRequests/${ALICE}`).set({ ...request(), email: 'bob@example.com' }));
  });

  it('nobody can file or read a request for someone else', async () => {
    await assertFails(bob().doc(`accountDeletionRequests/${ALICE}`).set(request()));
    await seed(`accountDeletionRequests/${ALICE}`, { userId: ALICE, status: 'pending' });
    await assertFails(bob().doc(`accountDeletionRequests/${ALICE}`).get());
    await assertFails(bob().collection('accountDeletionRequests').get());
    await assertFails(anon().doc(`accountDeletionRequests/${ALICE}`).get());
  });

  it('owner can withdraw their public Ratings profile before deletion', async () => {
    await seed(`ratingsProfiles/${ALICE}`, { userId: ALICE, eligibleForRatings: true, isActive: true });
    await assertSucceeds(alice().doc(`ratingsProfiles/${ALICE}`).update({ eligibleForRatings: false, isActive: false, updatedAt: ts() }));
  });
});

describe('server-only collections and default deny', () => {
  for (const p of [
    '_apple_transactions/123', '_apple_events/abc', 'ratingSubmissions/x', 'ratingVotes/x',
    'GrowthInvites/x', 'featureRequests/x', 'ratingsRateLimits/x', 'someUnknownCollection/x'
  ]) {
    it(`${p} is closed to clients`, async () => {
      await assertFails(alice().doc(p).get());
      await assertFails(alice().doc(p).set({ uid: ALICE }));
    });
  }
});
