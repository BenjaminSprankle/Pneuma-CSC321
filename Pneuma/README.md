# Pneuma | CSC321 final project

**Benjamin Sprankle · Web Application Development · Fall 2026**

**AI acknowledgment.** This project extends my existing Pneuma v0.94 app, which I developed by directing AI-generated code. I chose the scope of this update and approved the design changes. Gemini 4 Hydrogen generated the sharing, navigation, onboarding and desktop changes and their widget tests. Codex helped plan and review the changes, identify corrections, prepare the local demo, run checks and write the documentation.

Pneuma helps people share prayer requests, track personal goals and stay in touch through small groups called Circles. Each post can stay private, appear in the public feed, go to selected Circles or use both shared destinations.

## Run the local demo

From GitHub, clone or extract this repository and open the `Pneuma` folder. Complete [Rebuild from source](#rebuild-from-source) first to create `build/web`. The separately prepared classroom ZIP already contains that build. Open two terminals in this folder. Use Node.js 22, Java 21, the Firebase CLI and Python 3. The first start may download emulator files. Use a browser with internet access for Flutter and Firebase web libraries.

**Terminal 1** starts local Firebase Authentication and Cloud Firestore. If needed, install the tested CLI with `npm install -g firebase-tools@15.12.0`. Set Java 21 on your PATH.

```sh
firebase emulators:start --config firebase.demo.json --project demo-pneuma --only auth,firestore
```

**Terminal 2** creates three synthetic accounts, checks database permissions and serves the compiled app. Wait for the emulators to be ready first. Run the seed script once per fresh emulator session.

```sh
node tools/demo_check.cjs
python -m http.server 8173 --bind 127.0.0.1 --directory build/web
```

Use `python3` if that is the Python 3 command on your system. On Windows, use `firebase.cmd` if PowerShell blocks the Firebase script.

Open [the local demo](http://127.0.0.1:8173/) and sign in as **alex@example.test** with the local test password **Demo-Only-321!**. All three synthetic accounts use this password.

| Account | What to check |
| --- | --- |
| alex@example.test | Owner of six Circles. Open Prayers to see the seeded posts. |
| riley@example.test | Member with read-only access. Check the shared prayer in Group 1. |
| sam@example.test | Outside all six Circles. Check the empty Inbox and access to the public feed. |

The demo uses loopback ports 9099 and 8086. The setup script simulates verification and seeds memberships locally. Permission checks then use the signed-in accounts. Use synthetic data only. To reset, sign out, stop both terminals with Ctrl+C, and restart with fresh emulators. If a browser restores an old session, open a private window.

## What changed for the final

- The sharing picker previews the proposed audience, enforces five Circles before saving and explains unavailable or read-only selections. If a save fails, the picker stays open.
- Home and bottom navigation now have visible labels alongside the existing icons. The Inbox distinguishes an empty account, a filter with no matches, disabled notifications, loading and errors.
- A new user can open the public feed explicitly. Loading and failed requests hide that shortcut.
- Desktop prayer and goal lists have smaller cards and a creation button above the list. Mobile keeps the action in the scrolling list.

[15 features and demo steps](FEATURES.md) · [Small phone with enlarged text](previews/small-goals.png) · [Mobile](previews/mobile-goals.png) · [Desktop dark theme](previews/desktop-dark-goals.png)

## Verification and security

- Flutter 3.47.6 stable completed static analysis without issues and compiled the web release. All 38 automated Flutter tests passed. The previews use synthetic widget fixtures.
- The compiled browser demo was checked for sign-in, private and Circle prayer creation, list display, commenting, messaging, goal creation and sign-out. The access checks in `tools/demo_check.cjs` cover owner-only reads, Circle membership, restricted writers, the five-Circle cap, signed-out reads and the transition from public to private.
- Firebase Authentication handles passwords. Firestore rules enforce access and input constraints. The app uses Firestore document operations and Flutter text widgets. The included Firebase options contain synthetic demo identifiers. Production credentials and user data are excluded.
- Testing used the local emulators. External email delivery, production access and physical screen-reader behavior were outside this run.

## Rebuild from source

For a source checkout, install Flutter 3.47.6 stable and use the included lockfile. Run these commands from the project root. The final three commands prepare the release URLs, policies and help pages.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build web --release --no-pub --no-wasm-dry-run
node tools/stamp_web_release.cjs build/web
node tools/build_public_pages.cjs build/web
node tools/build_help_page.cjs build/web
```
