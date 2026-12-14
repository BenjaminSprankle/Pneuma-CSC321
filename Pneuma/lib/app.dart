// App-wide theme and the single entry gate for authentication.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'config/user_messages.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';

class PrayerApp extends StatefulWidget {
  const PrayerApp({super.key, this.auth, this.notice});

  // A failed startup disables authentication and never admits an offline session.
  final FirebaseAuth? auth;
  final String? notice;

  @override
  State<PrayerApp> createState() => _PrayerAppState();
}

class _PrayerAppState extends State<PrayerApp> {
  ThemeMode _themeMode = ThemeMode.light;
  bool _signingUp = false;
  String? _signupUid;
  int _authEpoch = 0;
  late final Stream<User?>? _users = widget.auth?.userChanges();

  // Build matching light/dark themes using Flutter's built-in Material widgets.
  ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    // Brand palette from the supplied PneumaLight guide. Its pale mint label
    // is incomplete; C9E7DC is sampled from the actual PDF swatch.
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF50BF97),
          brightness: brightness,
        ).copyWith(
          primary: dark ? const Color(0xFF50BF97) : const Color(0xFF013A40),
          onPrimary: dark ? const Color(0xFF0C1726) : const Color(0xFFFFFFFF),
          primaryContainer: dark
              ? const Color(0xFF013A40)
              : const Color(0xFF50BF97),
          onPrimaryContainer: dark
              ? const Color(0xFFC9E7DC)
              : const Color(0xFF0C1726),
          secondary: dark ? const Color(0xFFC9E7DC) : const Color(0xFF013A40),
          onSecondary: dark ? const Color(0xFF0C1726) : const Color(0xFFFFFFFF),
          secondaryContainer: dark
              ? const Color(0xFF23463F)
              : const Color(0xFFC9E7DC),
          onSecondaryContainer: dark
              ? const Color(0xFFC9E7DC)
              : const Color(0xFF013A40),
          tertiary: dark ? const Color(0xFFB6BEFF) : const Color(0xFF3333FF),
          onTertiary: dark ? const Color(0xFF16194A) : const Color(0xFFFFFFFF),
          tertiaryContainer: dark
              ? const Color(0xFF303A73)
              : const Color(0xFFE5E7FF),
          onTertiaryContainer: dark
              ? const Color(0xFFE5E7FF)
              : const Color(0xFF16194A),
          surface: dark ? const Color(0xFF0C1726) : const Color(0xFFF5FBF8),
          onSurface: dark ? const Color(0xFFEDF7F2) : const Color(0xFF0C1726),
          onSurfaceVariant: dark
              ? const Color(0xFFB7CDC4)
              : const Color(0xFF425E56),
          surfaceContainerLowest: dark
              ? const Color(0xFF08111D)
              : const Color(0xFFFFFFFF),
          surfaceContainerLow: dark
              ? const Color(0xFF132735)
              : const Color(0xFFEAF5F0),
          surfaceContainer: dark
              ? const Color(0xFF19313A)
              : const Color(0xFFE3F1EA),
          surfaceContainerHigh: dark
              ? const Color(0xFF203A40)
              : const Color(0xFFD9ECE4),
          surfaceContainerHighest: dark
              ? const Color(0xFF29464A)
              : const Color(0xFFC9E7DC),
          surfaceDim: dark ? const Color(0xFF0C1726) : const Color(0xFFD9ECE4),
          surfaceBright: dark
              ? const Color(0xFF29464A)
              : const Color(0xFFF5FBF8),
          outline: dark ? const Color(0xFF819E92) : const Color(0xFF658276),
          outlineVariant: dark
              ? const Color(0xFF34524E)
              : const Color(0xFFB8D2C6),
          inverseSurface: dark
              ? const Color(0xFFEDF7F2)
              : const Color(0xFF132735),
          onInverseSurface: dark
              ? const Color(0xFF0C1726)
              : const Color(0xFFEDF7F2),
          inversePrimary: dark
              ? const Color(0xFF013A40)
              : const Color(0xFF50BF97),
          surfaceTint: dark ? const Color(0xFF50BF97) : const Color(0xFF013A40),
        );
    final baseText = ThemeData(brightness: brightness).textTheme;
    // Keep long body text familiar; DIN provides contrast in headings and labels.
    final text = baseText.copyWith(
      headlineLarge: baseText.headlineLarge?.copyWith(
        fontFamily: 'D-DIN Condensed',
        fontWeight: FontWeight.w700,
        fontSize: 36,
        height: 1.15,
      ),
      headlineMedium: baseText.headlineMedium?.copyWith(
        fontFamily: 'D-DIN Condensed',
        fontWeight: FontWeight.w700,
        fontSize: 30,
        height: 1.2,
      ),
      headlineSmall: baseText.headlineSmall?.copyWith(
        fontFamily: 'D-DIN Condensed',
        fontWeight: FontWeight.w700,
        fontSize: 26,
        height: 1.2,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontFamily: 'D-DIN',
        fontWeight: FontWeight.w700,
        fontSize: 24,
        height: 1.25,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontFamily: 'D-DIN',
        fontWeight: FontWeight.w700,
        fontSize: 18,
        height: 1.3,
      ),
      titleSmall: baseText.titleSmall?.copyWith(
        fontFamily: 'D-DIN',
        fontWeight: FontWeight.w400,
        fontSize: 15,
        height: 1.3,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontFamily: 'D-DIN',
        fontWeight: FontWeight.w700,
        fontSize: 14,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(fontSize: 16, height: 1.5),
      bodyMedium: baseText.bodyMedium?.copyWith(fontSize: 15, height: 1.5),
      bodySmall: baseText.bodySmall?.copyWith(
        fontSize: 13,
        height: 1.4,
        color: colors.onSurfaceVariant,
      ),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      textTheme: text,
      appBarTheme: AppBarTheme(
        titleTextStyle: text.titleLarge?.copyWith(color: colors.onSurface),
      ),
      scaffoldBackgroundColor: colors.surface,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.all(18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  // Every home session belongs to a verified Firebase user.
  Widget _home(User user) => HomeScreen(
    key: ValueKey(user.uid),
    user: user,
    themeMode: _themeMode,
    onThemeChanged: (mode) => setState(() => _themeMode = mode),
    onSignOut: () => widget.auth!.signOut(),
  );

  // Signed-out users see login; unverified users must verify before entering.
  Widget _entry(User? user) {
    if (widget.auth == null) {
      return AuthScreen(notice: widget.notice ?? connectionUnavailableMessage);
    }
    // Account creation emits a user before the signup receipt is complete.
    // Keep that owned workflow in the guest navigator until it finishes.
    if (user == null || _signingUp) {
      final epoch = _authEpoch;
      return AuthScreen(
        auth: widget.auth,
        onSignupUserCreated: (uid) {
          if (mounted && epoch == _authEpoch) setState(() => _signupUid = uid);
        },
        onSignupInProgressChanged: (value) {
          if (!mounted || epoch != _authEpoch) return;
          setState(() {
            _signingUp = value;
            if (!value) _signupUid = null;
          });
        },
      );
    }
    if (!user.emailVerified) return VerificationScreen(auth: widget.auth!);
    return _home(user);
  }

  void _abortSignup() {
    if (!_signingUp) return;
    _signingUp = false;
    _signupUid = null;
    _authEpoch++;
  }

  Widget _sessionApp(Object session, Widget home) => MaterialApp(
    key: ValueKey(session),
    title: 'Pneuma · Beta V 0.94',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    themeMode: _themeMode,
    home: home,
  );

  // The session owns the whole Navigator, including pushed pages and dialogs.
  // Same-user token refreshes and theme changes keep normal navigation intact.
  @override
  Widget build(BuildContext context) {
    if (widget.auth == null) return _sessionApp('unavailable', _entry(null));
    return StreamBuilder<User?>(
      stream: _users,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          _abortSignup();
          return _sessionApp(
            'auth-error',
            const Scaffold(
              body: Center(
                child: Text('Unable to check sign-in. Please restart the app.'),
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _sessionApp(
            'waiting',
            const Scaffold(body: Center(child: CircularProgressIndicator())),
          );
        }
        if (_signingUp &&
            _signupUid != null &&
            widget.auth!.currentUser?.uid != _signupUid) {
          _abortSignup();
        }
        final user = snapshot.data;
        final session = user == null || _signingUp
            ? ('guest', _authEpoch)
            : (user.uid, user.emailVerified, _authEpoch);
        return _sessionApp(session, _entry(user));
      },
    );
  }
}
