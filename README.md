# Pneuma

**CSC321 Web Application Development · Benjamin Sprankle · Fall 2026**

Pneuma is a Flutter web app for prayer requests, personal goals and small groups called Circles. This final project extends my existing v0.94 app with clearer sharing controls, labeled navigation, first-visit actions and more compact desktop lists.

**AI acknowledgment.** I directed AI-assisted development of the original app and selected the changes for this project. Gemini generated UI changes and widget tests. Codex helped with review, fixes, testing, demo setup, screenshots and documentation.

[15 features and evidence](Pneuma/FEATURES.md) · [Run from source](Pneuma/README.md#rebuild-from-source) · [Application code](Pneuma/lib) · [Tests](Pneuma/test) · [Firestore rules](Pneuma/firestore.rules)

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

## Verification

All 38 Flutter tests passed. Static analysis reported zero issues and the web release built successfully. The [emulator checks](Pneuma/tools/demo_check.cjs) used three accounts to verify private and shared reads, restricted writing, the five-Circle limit, and a public post changing to private. The screenshots illustrate a separate interactive session after seeding the accounts.
