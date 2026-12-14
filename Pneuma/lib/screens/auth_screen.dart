// Login/sign-up and email verification. Firebase handles all credentials.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';

import '../widgets/version_link.dart';
import '../config/user_messages.dart';
import '../models/community_safety.dart';
import '../models/password_requirements.dart';
import 'community_screens.dart';
import '../widgets/contact_button.dart';
import '../widgets/policy_links.dart';

// Keep messages readable without exposing whether a login email exists.
String authMessage(FirebaseAuthException error) => switch (error.code) {
  'invalid-credential' ||
  'wrong-password' ||
  'user-not-found' => 'The email or password is incorrect.',
  'invalid-email' => 'Please enter a valid email address.',
  'email-already-in-use' =>
    'Unable to create this account. Try signing in or resetting your password.',
  'weak-password' ||
  'password-does-not-meet-requirements' => passwordRequirementsMessage,
  'too-many-requests' => 'Too many attempts. Please wait and try again.',
  'network-request-failed' => 'Check your connection and try again.',
  _ => 'Something went wrong. Please try again.',
};

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    this.auth,
    this.notice,
    this.onSignupInProgressChanged,
    this.onSignupUserCreated,
  });

  final FirebaseAuth? auth;
  final String? notice;
  final ValueChanged<bool>? onSignupInProgressChanged;
  final ValueChanged<String>? onSignupUserCreated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _message;
  User? _signupUser;
  bool get _canEdit => !_busy && _signupUser == null;

  // Release text controllers when this screen leaves the widget tree.
  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  // New accounts have validation; existing passwords are accepted unchanged.
  Future<void> _submit() async {
    if (_busy || widget.auth == null || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    if (_signUp) widget.onSignupInProgressChanged?.call(true);
    try {
      if (_signUp) {
        // Retry unfinished signup without creating another account or asking
        // for acceptance again. Input remains fixed once Auth creates the user.
        if (_signupUser == null) {
          final result = await widget.auth!.createUserWithEmailAndPassword(
            email: _email.text.trim(),
            password: _password.text, // Never trim passwords.
          );
          _signupUser = result.user!;
        }
        final user = _signupUser!;
        widget.onSignupUserCreated?.call(user.uid);
        if (!mounted || widget.auth!.currentUser?.uid != user.uid) {
          // Never finish/retry a receipt for an account that has signed out.
          return;
        }
        await recordSignupAcceptance(FirebaseFirestore.instance, user.uid);
        await user.updateDisplayName(_name.text.trim());
        await user.sendEmailVerification();
        widget.onSignupInProgressChanged?.call(false);
      } else {
        await widget.auth!.signInWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
      // The app's authentication stream decides which screen opens next.
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(
          () => _message = _signupUser == null
              ? authMessage(error)
              : 'Your account was created, but signup is unfinished. ${authMessage(error)} Tap Finish signup to retry.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = _signupUser == null
              ? 'Unable to finish. Please try again.'
              : 'Your account was created, but signup is unfinished. Check your connection and tap Finish signup to retry.',
        );
      }
    } finally {
      if (_signUp && _signupUser == null) {
        widget.onSignupInProgressChanged?.call(false);
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exitSignup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.auth!.signOut();
      if (mounted) {
        setState(() {
          _signupUser = null;
          _signUp = false;
          _message = 'You are logged out. Your sign-in account has already been created.';
          _password.clear();
          _confirmation.clear();
          _form.currentState?.reset();
        });
      }
      widget.onSignupInProgressChanged?.call(false);
    } on FirebaseAuthException catch (error) {
      if (mounted) setState(() => _message = authMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Reset needs an email only, and always uses the same success message.
  Future<void> _resetPassword() async {
    if (_busy || widget.auth == null) return;
    if (!_email.text.trim().contains('@')) {
      setState(
        () => _message = 'Enter your email above to reset your password.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.auth!.sendPasswordResetEmail(email: _email.text.trim());
      if (mounted) {
        setState(
          () => _message =
              'If an account exists, a reset link will arrive by email.',
        );
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(
          () => _message = error.code == 'user-not-found'
              ? 'If an account exists, a reset link will arrive by email.'
              : authMessage(error),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Unable to send the link. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _passwordField() => TextFormField(
    controller: _password,
    enabled: _canEdit,
    obscureText: !_showPassword,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [
      _signUp ? AutofillHints.newPassword : AutofillHints.password,
    ],
    decoration: InputDecoration(
      labelText: 'Password',
      helperText: _signUp ? passwordRequirementsMessage : null,
      helperMaxLines: 3,
      suffixIcon: IconButton(
        tooltip: _showPassword ? 'Hide password' : 'Show password',
        onPressed: () => setState(() => _showPassword = !_showPassword),
        icon: Icon(
          _showPassword
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
        ),
      ),
    ),
    validator: (value) {
      if (value == null || value.isEmpty) {
        return 'Enter your password.';
      }
      return _signUp ? newPasswordError(value) : null;
    },
    onFieldSubmitted: (_) {
      if (!_signUp) _submit();
    },
  );

  Widget _signupAcceptance(Color errorColor) => FormField<bool>(
    initialValue: false,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (confirmed) => confirmed == true ? null : 'Confirm you are 18 or older and accept the Community Rules and Community Terms.',
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: field.value ?? false,
          onChanged: !_canEdit ? null : (checked) => field.didChange(checked),
          title: const Text(
            'I am 18 or older and accept the Community Rules and Community Terms.',
          ),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        if (field.hasError)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(field.errorText!, style: TextStyle(color: errorColor)),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final connected = widget.auth != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Ruach means breath, wind, or spirit; this is the app wordmark.
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.asset(
                            'assets/branding/ruach-v094.png',
                            width: 84,
                            height: 84,
                            semanticLabel: 'Ruach — רוח',
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'PNEUMA',
                        style: TextStyle(
                          color: colors.primary,
                          fontFamily: 'D-DIN Condensed',
                          letterSpacing: 4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Wind, breath, spirit.',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'A place to pray and grow together.\nOpen beta — adults 18+ are welcome to sign up.',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      // Login and sign-up share this form without sharing validators.
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('Log in')),
                          ButtonSegment(value: true, label: Text('Sign up')),
                        ],
                        selected: {_signUp},
                        showSelectedIcon: false,
                        onSelectionChanged: !_canEdit
                            ? null
                            : (value) => setState(() {
                                _signUp = value.first;
                                _message = null;
                                _form.currentState?.reset();
                              }),
                      ),
                      const SizedBox(height: 24),
                      if (_signUp) ...[
                        TextFormField(
                          controller: _name,
                          enabled: _canEdit,
                          decoration: const InputDecoration(
                            labelText: 'Your name',
                          ),
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                          maxLength: 50,
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter your name.'
                              : contentError(value),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _email,
                        enabled: _canEdit,
                        decoration: const InputDecoration(labelText: 'Email'),
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        autocorrect: false,
                        validator: (value) =>
                            value == null ||
                                !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(value.trim())
                            ? 'Enter a valid email.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _passwordField(),
                      if (_signUp) ...[
                        const PolicyLinks(),
                        TextButton(
                          onPressed: () => pushScreen(
                            context,
                            (_) => const CommunityRulesScreen(),
                          ),
                          child: const Text(
                            'Read Community Rules and Community Terms',
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _confirmation,
                          enabled: _canEdit,
                          obscureText: !_showPassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                            labelText: 'Confirm password',
                          ),
                          validator: (value) => value != _password.text
                              ? 'Passwords must match.'
                              : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 12),
                        _signupAcceptance(colors.error),
                      ],
                      if (!_signUp)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: connected && !_busy
                                ? _resetPassword
                                : null,
                            child: const Text('Forgot password?'),
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (_message != null) ...[
                        Text(
                          _message!,
                          style: TextStyle(color: colors.primary),
                        ),
                        const SizedBox(height: 16),
                      ],
                      FilledButton(
                        onPressed: connected && !_busy ? _submit : null,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _signupUser != null
                                    ? 'Finish signup'
                                    : _signUp
                                    ? 'Create account'
                                    : 'Log in',
                              ),
                      ),
                      if (_signupUser != null)
                        TextButton(
                          onPressed: _busy ? null : _exitSignup,
                          child: const Text('Log out'),
                        ),
                      // Startup failures disable sign-in; there is no bypass into sample data.
                      if (!_signUp) const PolicyLinks(),
                      const VersionLink(),
                      if (!connected) ...[
                        const SizedBox(height: 20),
                        Text(
                          widget.notice ?? connectionUnavailableMessage,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Text(
                        'A little time. A deeper connection.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      const ContactButton(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Keep unverified accounts here until Firebase confirms their email address.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key, required this.auth});
  final FirebaseAuth auth;

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  bool _busy = false;
  String? _message;
  DateTime? _lastSent;

  // Check verification, resend the email, or sign out with one loading state.
  Future<void> _act(String action) async {
    if (_busy) return;
    if (action == 'resend' &&
        _lastSent != null &&
        DateTime.now().difference(_lastSent!).inSeconds < 60) {
      setState(
        () =>
            _message = 'Please wait a minute before requesting another email.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (action == 'check') {
        await widget.auth.currentUser!.reload();
        if (widget.auth.currentUser?.emailVerified == true) {
          await widget.auth.currentUser!.getIdToken(true);
        } else if (mounted) {
          setState(
            () => _message = 'Your email is not verified yet. Check your inbox and spam folder.',
          );
        }
      } else if (action == 'resend') {
        await widget.auth.currentUser!.sendEmailVerification();
        _lastSent = DateTime.now();
        if (mounted) setState(() => _message = 'Verification email sent.');
      } else {
        await widget.auth.signOut();
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) setState(() => _message = authMessage(error));
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Unable to finish. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.mark_email_unread_outlined,
                  size: 60,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 24),
                Text(
                  'Check your inbox',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'Verify ${widget.auth.currentUser?.email ?? "your email"} to join your prayer community.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (_message != null) ...[
                  Text(_message!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                ],
                FilledButton(
                  onPressed: _busy ? null : () => _act('check'),
                  child: Text(_busy ? 'Please wait…' : 'I verified my email'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _act('resend'),
                  child: const Text('Resend verification email'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _act('signout'),
                  child: const Text('Back to login'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
