# PaharPath web admin

Standalone Vite + React admin dashboard. Install dependencies with `npm install`,
copy `.env.example` to `.env.local`, fill in the Firebase web app configuration
values, then run `npm run dev`. Firebase configuration is read from the
`VITE_FIREBASE_*` variables and is not a service-account credential.

Enable **Email/Password** in Firebase Authentication. To grant dashboard access,
create a Firestore document at `admins/{userUid}` for each allowed account.
Places are read from `places`; each place's reviews/ratings are expected in
`places/{placeId}/ratings`, with a numeric `rating` (1–5) and optional `review`,
`comment`, or `text` field. The dashboard reads `ratingSum`, `ratingCount`, and
`averageRating` from each place. Deleting a rating updates those three aggregate
fields and deletes the rating in one Firestore transaction.

Configure Firestore rules to allow signed-in admins to read places and ratings
and to delete ratings/update place aggregates. The app-side admin document check
is a UI access gate; rules must independently enforce authorization.

Run `npm run build` to validate the production bundle. For a manual smoke test,
sign in with an authorized account, select a place, inspect its distribution
and reviews, delete a test review, and verify both the aggregate fields and
rating document in Firestore. Also confirm an account without `admins/{uid}`
returns to the sign-in screen.
