# Ratings client-side Elo security

## Current architecture

Ratings has no custom API. The iOS client reads eligible profiles and commits a
choice, session update, candidate Elo changes, weekly counters, pair history,
and the rater's choice document in one Firestore transaction.

Security Rules constrain that transaction:

- Authentication and ownership are required for choices, pair history, photo
  history, and `ratingSessions`.
- A comparison ID is immutable after creation. A candidate update must name
  that comparison through `lastComparisonId`.
- Candidate Elo may move by at most 40 points and the stored league must match
  the resulting Elo threshold.
- Win, loss, received-rating, and weekly counters must change consistently with
  the accepted comparison.
- Candidate Elo cannot change when `affectedElo` is false.
- Session timestamp arrays are bounded to 60 entries.
- Ratings images are private, immutable JPEG objects under
  `ratings/{userId}/{photoId}.jpg`; clients cannot list another user's prefix.

## Limitation of a client-only Elo transaction

Firestore Rules can validate document shape, ownership, bounded deltas, and
cross-document consistency. They cannot independently calculate the complete
Elo formula, prove that a tap came from a human, reliably classify automation,
or prevent a modified client and colluding accounts from submitting transactions
that satisfy every permitted bound. A client can also propose session metrics;
the server timestamp and rules narrow manipulation but do not make those
behavioral measurements authoritative.

This implementation therefore provides meaningful abuse resistance, not a
server-authoritative anti-cheat boundary. Comparisons retain `abuseFlags` and
`affectedElo`, so suspicious choices remain auditable without influencing Elo
at high confidence.

## Optional callable-function migration

For stronger enforcement, move only the transaction boundary to an authenticated
Firebase callable function:

1. Keep the SwiftUI screens, local image validation, photo manager, and
   leaderboard reads unchanged.
2. Send the comparison ID, candidate/photo IDs, selected side, measured decision
   duration, and session ID to the callable.
3. In the Firebase Admin SDK, read both profiles and the session, apply rate
   limits and Elo, reset ISO-week fields, then write the same comparison/profile/
   choice/session documents atomically.
4. Return the existing `RatingsVoteReceipt` shape.
5. Deny client writes to candidate Elo, comparisons, and rating sessions after
   the callable is deployed.

This migration requires no FastAPI service and does not require exposing Storage
paths publicly.

## Deployment checklist

1. Review and deploy `database_rules.md` as the project's Firestore Rules.
2. Review and deploy `Imagestore_rules.md` as Firebase Storage Rules.
3. Deploy `firestore.indexes.json` and wait until every Ratings profile index is
   enabled before opening leaderboard traffic.
4. Confirm existing `ratingsProfiles` documents have `eligibleForRatings`,
   `isActive`, `activePhotoId`, `elo`, and a league derived from Elo.
5. Backfill canonical counters (`receivedRatingCount`, `wins`, `losses`) and
   current ISO-week fields for legacy profiles if they already have comparisons.
6. Test with two non-production Firebase users: activate photos, cast a choice,
   confirm both profile updates and the comparison are atomic, then verify the
   61st choice inside ten minutes is stored with `affectedElo: false`.
