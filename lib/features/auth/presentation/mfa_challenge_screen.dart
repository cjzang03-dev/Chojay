import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_theme.dart';
import '../data/auth_providers.dart';

/// True when the account has two-factor login set up (on the website) but
/// this session hasn't entered a code yet. The database refuses requests
/// until it does, so the app asks for the code before anything else.
bool needsMfaCode() {
  final aal = supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  return aal.currentLevel == AuthenticatorAssuranceLevels.aal1 &&
      aal.nextLevel == AuthenticatorAssuranceLevels.aal2;
}

class MfaChallengeScreen extends ConsumerStatefulWidget {
  const MfaChallengeScreen({super.key});

  @override
  ConsumerState<MfaChallengeScreen> createState() => _MfaChallengeScreenState();
}

class _MfaChallengeScreenState extends ConsumerState<MfaChallengeScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from your authenticator app.');
      return;
    }
    final factor = supabase.auth.currentUser?.factors
        ?.where((f) => f.factorType == FactorType.totp && f.status == FactorStatus.verified)
        .firstOrNull;
    if (factor == null) {
      context.go('/');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await supabase.auth.mfa.challengeAndVerify(factorId: factor.id, code: code);
      ref.invalidate(currentProfileProvider);
      if (mounted) context.go('/');
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'That code didn\'t work. Codes change every 30 seconds — try the newest one.';
          _code.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          children: [
            const Icon(Icons.verified_user_outlined, size: 44, color: AppColors.himalayanGreen),
            const SizedBox(height: 16),
            Text('Enter your code', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
              'This account uses two-factor login. Open your authenticator app '
              '(for example Google Authenticator) and enter the 6-digit code for '
              'Journey in Bhutan.',
              style: TextStyle(color: AppColors.stoneGrey, height: 1.5),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              enabled: !_busy,
              autofocus: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: 7,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, letterSpacing: 8),
              decoration: InputDecoration(counterText: '', errorText: _error, hintText: '000000'),
              onSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _busy ? null : _verify,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Continue'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : () => supabase.auth.signOut(),
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
