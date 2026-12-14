// Synthetic Firebase identifiers for the local classroom demo only.
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static const currentPlatform = FirebaseOptions(
    apiKey: 'demo-pneuma-local',
    appId: '1:123456789000:web:0000000000000000000000',
    messagingSenderId: '123456789000',
    projectId: 'demo-pneuma',
    authDomain: 'demo-pneuma.firebaseapp.com',
  );
}
