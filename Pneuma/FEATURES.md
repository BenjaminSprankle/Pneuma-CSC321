# Pneuma | CSC321 feature evidence

Pneuma is a Flutter web app for prayer requests, goals, and Circles. The existing v0.94 project predates this improvement batch. The batch improves sharing, navigation labels, first-visit guidance, and desktop layouts. The steps below apply to the local classroom release.

## Fifteen demonstrable functions

“Fixture” means an automated test with synthetic data exercised the named behavior. “Source” means the implementation was inspected and the proposed demo still needs a run. Use synthetic accounts and content for all demos.

| # | Function | Demo and expected result | Edge case | Evidence |
| --- | --- | --- | --- | --- |
| 1 | Register | Submit a valid email and password. The app moves through account setup to verification. | Retry after setup fails without creating a second account. | Fixture covers retry in `test/app_session_test.dart`. The demo script registers synthetic users and simulates verification. |
| 2 | Sign in | Enter existing credentials. A verified account opens the app. | An existing account with a short password can still attempt login. | Fixture covers password passthrough in `test/app_session_test.dart`. Browser login passed with the local Auth emulator. |
| 3 | Sign out | Open a private detail and sign out. The old route and dialog are cleared. | Switch accounts with a private screen open. | Fixture in `test/app_session_test.dart`. Browser sign-out returned to login. |
| 4 | Reset password | Enter an email and request a reset from the sign-in screen. | Try an invalid email and confirm the app displays feedback. | Source in `lib/screens/auth_screen.dart`. Delivery is unverified. |
| 5 | Edit profile | Save a display name or biography and reopen the account screen. | Try a name beyond the permitted length. | Source in `lib/screens/account_screens.dart` and `lib/models/firebase_store.dart`. |
| 6 | Create a prayer | Create a titled prayer and save it for yourself. It appears under Prayers. | Leave without saving to avoid publishing the draft. | Browser demo passed for creation, saving privately and seeing the post in Prayers. Draft behavior is documented in `lib/screens/post_screens.dart`. |
| 7 | Create a goal | Enter a title and valid duration. The saved goal appears under Goals. | Enter an invalid duration and confirm validation feedback. | Browser demo passed for [a 14-day goal](previews/pneuma-goal.jpg). Invalid duration is a manual check. |
| 8 | Check in on a goal | Open a goal and record progress. Reopen it to see the recorded check-in. | Reopen the goal after a check-in on the same day and inspect the presented state. | Source in `lib/screens/post_screens.dart` and `lib/models/firebase_store.dart`. |
| 9 | Set a post audience | Select public, private, or eligible Circles. Read the preview before saving. | A sixth Circle is blocked. A failed save keeps the picker open. | Batch-modified. Fixture in `test/sharing_screen_test.dart` covers the picker. The Firestore emulator independently enforced the visibility rules and Circle cap. |
| 10 | Comment on a post | Open a visible post, write a comment, and check the thread. | Try submitting an empty comment. | Browser demo passed for [posting a comment](previews/pneuma-comment.jpg) and seeing its count in [Group 1](previews/pneuma-circle.jpg). |
| 11 | Filter Inbox updates | Select Progress and see goal-related updates. | Clear an empty filter with Show all updates. | Batch-modified. Fixtures in `test/home_navigation_test.dart` and `test/first_visit_desktop_test.dart`. |
| 12 | Switch feed mode | Use View public feed from the empty For You view. Matching public posts appear. | On load failure the contextual button is hidden and retry remains available. | Batch-modified. Fixture in `test/first_visit_desktop_test.dart`. |
| 13 | Search the Feed | Enter a hashtag and inspect the matching public results. | Try a hashtag with no matches. | Source in `lib/screens/feed_screen.dart` and `lib/models/feed_search.dart`. The feed fixture covers preserving an active tag when switching modes. |
| 14 | Join a Circle | Open a public Circle and join. It appears among your memberships. | Confirm private membership follows the invitation flow. | Source in `lib/screens/circles_screens.dart` and `lib/models/firebase_store.dart`. |
| 15 | Send a Circle message | Open a writable Circle and send a message. It appears in the thread. | Check the experience for a member with read-only access. | Browser demo passed for a message posted by the Group 1 owner. The read-only chat experience remains a manual check. |

## Demo order and verification

1. Sign in with a synthetic account. Open the empty Inbox, inspect the labeled navigation, and create a prayer.
2. Preview its sharing destinations, check the five-Circle limit with fixtures, and save for yourself.
3. Create a goal and check in. Filter the Inbox. Open the Feed, switch to Public, and search by hashtag.
4. Use two synthetic accounts to check profile changes, comments, and Circle workflows. Verify sign-out clears private navigation.


