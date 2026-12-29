# Pneuma · Prayer requests, goals and small groups

**CSC321 Web Application Development · Benjamin Sprankle · Fall 2026**

A Flutter web app where people can keep a prayer private, share it with up to five small groups called Circles, post it publicly or combine those audiences. The app also supports personal goals, comments and Circle messages.

[Feature walkthrough](Pneuma/FEATURES.md) · [Demo instructions](Pneuma/README.md#run-the-local-demo) · [Application code](Pneuma/lib) · [Tests](Pneuma/test)

## What changed for the final

I extended my existing v0.94 app to make sharing decisions easier to check before saving. The picker previews the audience and disables a sixth Circle. I also added labels to navigation, first-visit actions in the Inbox and more compact desktop lists for prayers and goals.

**AI acknowledgment.** I directed AI-assisted development of the original app and selected the changes for this project. Gemini generated UI changes and widget tests. Codex helped with review, fixes, testing, demo setup, screenshots and documentation.

## Screenshots

These screenshots come from the compiled Flutter web app running against local Firebase emulators with synthetic accounts. Select any image to open it at full size.

### Sharing a prayer

The empty Inbox offers a New prayer action. For “Our study group,” Alex selects five Circles and leaves public sharing off. The picker disables Group 6. The saved request appears first in Prayers.

| [Signed-in Inbox](Pneuma/previews/pneuma-inbox.jpg) | [Five-Circle limit](Pneuma/previews/pneuma-sharing.jpg) | [Saved prayer](Pneuma/previews/pneuma-prayers.jpg) |
|:---:|:---:|:---:|
| [![Inbox with New prayer and Explore feed](Pneuma/previews/pneuma-inbox.jpg)](Pneuma/previews/pneuma-inbox.jpg) | [![Five Circles selected and Group 6 disabled](Pneuma/previews/pneuma-sharing.jpg)](Pneuma/previews/pneuma-sharing.jpg) | [![Our study group saved at the top of Prayers](Pneuma/previews/pneuma-prayers.jpg)](Pneuma/previews/pneuma-prayers.jpg) |

### Following up and setting goals

Alex adds a comment about the next meeting. Group 1 shows the same request with one comment. The Goals screen shows a separate daily reading goal with 14 planned check-ins.

| [Posted comment](Pneuma/previews/pneuma-comment.jpg) | [Group 1](Pneuma/previews/pneuma-circle.jpg) | [Reading goal](Pneuma/previews/pneuma-goal.jpg) |
|:---:|:---:|:---:|
| [![Comment visible under the saved prayer](Pneuma/previews/pneuma-comment.jpg)](Pneuma/previews/pneuma-comment.jpg) | [![The same prayer in a private Circle with one comment](Pneuma/previews/pneuma-circle.jpg)](Pneuma/previews/pneuma-circle.jpg) | [![Goal details with a 14-day reading schedule](Pneuma/previews/pneuma-goal.jpg)](Pneuma/previews/pneuma-goal.jpg) |

[Sign-in screen](Pneuma/previews/pneuma-login.jpg) · [Desktop dark theme, widget preview](Pneuma/previews/desktop-dark-goals.png) · [Enlarged text, widget preview](Pneuma/previews/small-goals.png)

## How sharing works

- [The Flutter entry point](Pneuma/lib/main.dart) connects the demo to local Firebase Authentication and Firestore emulators.
- [The sharing screen](Pneuma/lib/screens/post_screens.dart) previews the audience. [FirebaseStore](Pneuma/lib/models/firebase_store.dart) manages subscriptions and queues writes for the signed-in user.
- [Firestore rules](Pneuma/firestore.rules) check who can read or change records and enforce the Circle limit independently of the picker.

## Run the local demo

Start in [`Pneuma/`](Pneuma/). The project documents Flutter 3.47.6, Node.js 22, Java 21, the Firebase CLI and Python 3. Follow the [web build steps](Pneuma/README.md#rebuild-from-source) first. The checkout does not include a compiled web build.

In one terminal, start the local services.

```sh
firebase emulators:start --config firebase.demo.json --project demo-pneuma --only auth,firestore
```

Once the emulators are ready, run the following in a second terminal from the same directory.

```sh
node tools/demo_check.cjs
python -m http.server 8173 --bind 127.0.0.1 --directory build/web
```

Open [the local app](http://127.0.0.1:8173/) and use the [synthetic demo accounts](Pneuma/README.md#run-the-local-demo). Run the seed and access checks once per fresh emulator session.

## Testing and limits

Run `flutter analyze --no-pub` and `flutter test --no-pub` after resolving dependencies. The [course verification record](Pneuma/README.md#verification-and-security) reports 38 passing tests, clean static analysis and a successful web build. The [emulator checks](Pneuma/tools/demo_check.cjs) exercise three accounts, including a public post becoming private and a restricted writer attempting a change.

This edition uses synthetic data. Production access, external email delivery and physical screen-reader behavior were outside the classroom verification.
