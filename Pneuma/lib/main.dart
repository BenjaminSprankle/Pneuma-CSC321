// CSC321 | Pneuma, built on Ben Sprankle's existing v0.94 project.
// AI acknowledgment: Ben directed AI-assisted development of the original app.
// Gemini generated the final UI changes and widget tests. Codex supported
// planning, review, corrections, testing, local demo setup and documentation.
// App entry point: initialize Firebase, then open the Flutter application.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'config/user_messages.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'D-DIN',
    ], await rootBundle.loadString('assets/fonts/SIL Open Font License.txt'));
  });
  // Beta always starts with Firebase; there is no offline sample-data entry.
  FirebaseAuth? auth;
  String? notice;

  // Use Firebase for real login. Never reuse the Fidget app's Firebase project.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    auth = FirebaseAuth.instance;
    // Disable persistent disk caching for this beta; private data is not retained across accounts.
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
    );
    if (Firebase.app().options.projectId == 'demo-pneuma') {
      await auth.useAuthEmulator('127.0.0.1', 9099);
      FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8086);
    }
  } on UnsupportedError {
    notice = unsupportedPlatformMessage;
  } on FirebaseException catch (error) {
    // Log only the error code; passwords and tokens are never logged.
    debugPrint('Firebase startup failed: ${error.code}');
    auth = null;
    notice = connectionUnavailableMessage;
  }

  runApp(PrayerApp(auth: auth, notice: notice));
}

