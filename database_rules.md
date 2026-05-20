rules_version = '2';service cloud.firestore {match /databases/{database}/documents {

/* ========== Helpers ========== */
function signedIn() {
  return request.auth != null;
}
function hasAuthEmail() {
  return signedIn() && request.auth.token.email != null;
}

// Safe accessors
function hasExisting(field) {
  return field in resource.data;
}
function hasIncoming(field) {
  return field in request.resource.data;
}

// Identity checks
function isOwnerExisting() {
  return signedIn() && hasExisting('ownerUid') && resource.data.ownerUid == request.auth.uid;
}
function isOwnerIncoming() {
  return signedIn() && hasIncoming('ownerUid') && request.resource.data.ownerUid == request.auth.uid;
}
function ownerImmutable() {
  return !hasIncoming('ownerUid') || (hasExisting('ownerUid') && request.resource.data.ownerUid == resource.data.ownerUid);
}

function emailMatchesExisting() {
  return hasAuthEmail() && hasExisting('email') && resource.data.email == request.auth.token.email;
}
function emailMatchesIncoming() {
  return hasAuthEmail() && hasIncoming('email') && request.resource.data.email == request.auth.token.email;
}
function emailImmutable() {
  return !hasIncoming('email') || (hasExisting('email') && request.resource.data.email == resource.data.email);
}

// Freeze plan/subscription-type fields on Users
function planImmutable() {
  return
    (!hasIncoming('plan') || (hasExisting('plan') && request.resource.data.plan == resource.data.plan)) &&
    (!hasIncoming('subscription') || (hasExisting('subscription') && request.resource.data.subscription == resource.data.subscription)) &&
    (!hasIncoming('tier') || (hasExisting('tier') && request.resource.data.tier == resource.data.tier));
}

// Require fields on create
function requires(keys) {
  return request.resource.data.keys().hasAll(keys);
}

// Chats: lock participants after create
function participantsImmutable() {
  return !hasIncoming('participantUids') || (hasExisting('participantUids') && request.resource.data.participantUids == resource.data.participantUids);
}

/* -------- Referral credit guard: allow referrer increment by referred user -------- */
function isReferralIncrementFor(uid) {
  // There must be a Referrals/{referredId == auth.uid} doc that credits this uid
  let refDoc = get(/databases/$(database)/documents/Referrals/$(request.auth.uid));
  return refDoc.exists()
         && refDoc.data().status == 'credited'
         && refDoc.data().referrerId == uid
         // Only allow +1 to referralsCount
         && hasExisting('referralsCount')
         && hasIncoming('referralsCount')
         && request.resource.data.referralsCount == resource.data.referralsCount + 1
         // Still enforce no plan/tier/subscription tampering
         && planImmutable();
}

/* ========== Referral Directory (CODE -> ownerUid) ========== */
match /ReferralDirectory/{code} {
  allow read: if true;

  allow create: if signedIn()
                && requires(['ownerUid'])
                && request.resource.data.ownerUid == request.auth.uid;

  allow update, delete: if isOwnerExisting() && ownerImmutable();
}



/* ========== Users (PRIMARY) ========== */

match /Users/{uid} {allow read: if signedIn() && request.auth.uid == uid;allow create: if signedIn() && request.auth.uid == uid;

// Allow self-updates, but freeze plan/subscription/tier.allow update: if signedIn()&& request.auth.uid == uid&& planImmutable();

// NEW: Allow the referred user to increment the REFERRER's referralsCount by +1allow update: if signedIn() && isReferralIncrementFor(uid);

allow delete: if signedIn() && request.auth.uid == uid;

match /{sub}/{doc} {allow read, write: if signedIn() && request.auth.uid == uid;}}

/* ========== Scans ========== */
match /Scans/{id} {
  allow read: if isOwnerExisting() || emailMatchesExisting();

  allow create: if
    (isOwnerIncoming() || emailMatchesIncoming())
    && (hasIncoming('ownerUid') || hasIncoming('email'));

  allow update, delete: if
    (
      (isOwnerExisting() && ownerImmutable())
      || (emailMatchesExisting() && emailImmutable())
    );
}

/* ========== Ratings ========== */
match /Ratings/{id} {
  allow read: if isOwnerExisting();
  allow create: if isOwnerIncoming();
  allow update, delete: if isOwnerExisting() && ownerImmutable();
}

/* ========== Referrals ========== */
match /Referrals/{id} {
  // Let the signed-in user "get" their own doc so tx.get() existence checks don't 403
  allow get: if signedIn() && request.auth.uid == id;

  // Other reads: public or involved parties
  allow read: if (hasExisting('public') && resource.data.public == true)
              || (signedIn() && hasExisting('referredId') && resource.data.referredId == request.auth.uid)
              || (signedIn() && hasExisting('referrerId') && resource.data.referrerId == request.auth.uid);

  // Create allowed only by referred user, with matching id
  allow create: if signedIn()
                && (request.resource.id == request.auth.uid)
                && requires(['referredId'])
                && (request.resource.data.referredId == request.auth.uid);

  // OPTIONAL: allow exactly one upgrade from self -> credited (for placeholder pattern)
  allow update: if signedIn()
                && (resource.id == request.auth.uid)
                && hasExisting('status') && resource.data.status == 'self'
                && (!hasExisting('referrerId') || resource.data.referrerId == null)
                && hasIncoming('status') && request.resource.data.status == 'credited'
                && hasIncoming('referrerId') && (request.resource.data.referrerId is string)
                && hasExisting('referredId') && resource.data.referredId == request.auth.uid
                && (!hasIncoming('referredId') || request.resource.data.referredId == resource.data.referredId);

  allow delete: if false;
}

/* ========== Chatbot chats ========== */
match /CHATBOT_CHATS/{chatId} {
  allow read: if isOwnerExisting()
              || (signedIn() && hasExisting('participantUids') && request.auth.uid in resource.data.participantUids)
              || emailMatchesExisting();

  allow create: if
    (isOwnerIncoming()
      || (signedIn() && hasIncoming('participantUids') && request.auth.uid in request.resource.data.participantUids)
      || emailMatchesIncoming());

  allow update, delete: if
    (
      isOwnerExisting()
      || (signedIn() && hasExisting('participantUids') && request.auth.uid in resource.data.participantUids)
      || emailMatchesExisting()
    )
    && ownerImmutable()
    && emailImmutable()
    && participantsImmutable();
}

/* ========== Default deny ========== */
match /{document=**} {
  allow read, write: if false;
}

}}