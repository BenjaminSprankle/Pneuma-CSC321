import 'package:firebase_core/firebase_core.dart';

const connectionUnavailableMessage =
    'Unable to connect. Check your connection and restart the app.';
const unsupportedPlatformMessage =
    'This device is not supported yet. Use Chrome, Android, or iOS.';

// Backend details belong in diagnostics, not in messages shown to members.
String dataErrorMessage(Object error) {
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' =>
        'You do not have access to this content or action.',
      'unauthenticated' => 'Please sign in again to continue.',
      'unavailable' || 'deadline-exceeded' || 'network-request-failed' =>
        'Unable to connect. Check your connection and try again.',
      'resource-exhausted' ||
      'too-many-requests' => 'Please wait a moment and try again.',
      'not-found' => 'This item is no longer available.',
      'aborted' => 'This item changed. Please try again.',
      _ => 'Something went wrong. Please try again.',
    };
  }
  // These are deliberate app messages for blocked actions and cleanup states.
  if (error is StateError) return error.message.toString();
  return 'Something went wrong. Please try again.';
}
