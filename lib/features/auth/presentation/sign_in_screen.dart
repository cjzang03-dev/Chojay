import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_dialog.dart';
import '../../itineraries/data/itineraries_providers.dart';
import '../data/auth_providers.dart';
import '../data/auth_repository.dart';
import 'partner_entry_screen.dart';

/// The app's front door. Unlike the website (browse-first, sign-in only at
/// booking), the app asks for sign-in immediately: this is for people
/// already committed to using the product, not casual browsers. Kept to a
/// single deliberate action — modeled on the speed of Klook/Grab/Lyft's
/// sign-in screens — with no role picker: anyone signing in here is a
/// tourist by default.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _isSigningIn = false;
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Accounts made on the website with an email and password sign in here.
  Future<void> _signInWithEmail() async {
    final email = _email.text.trim();
    if (!email.contains('@') || _password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email and password.')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _isSigningIn = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .signInWithEmail(email, _password.text);
    } on AuthException catch (e) {
      if (!mounted) return;
      final wrong = e.message.toLowerCase().contains('invalid login');
      await showErrorDialog(
        context,
        title: 'Sign-in failed',
        error: wrong
            ? 'That email and password don\'t match an account. If you signed up with Google, use Continue with Google.'
            : e.message,
      );
    } catch (e) {
      if (!mounted) return;
      await showErrorDialog(context, title: 'Sign-in failed', error: e);
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  Future<void> _continueWithGoogle() async {
    setState(() => _isSigningIn = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .signInWithGoogle(SignupIntent.tourist);
    } catch (e) {
      if (!mounted) return;
      await showErrorDialog(context, title: 'Sign-in failed', error: e);
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final heroPhoto = ref.watch(signInHeroPhotoProvider).valueOrNull;

    return Scaffold(
      body: Column(
        children: [
          Expanded(flex: 4, child: _HeroPanel(photoUrl: heroPhoto)),
          Expanded(
            flex: 6,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isSigningIn ? null : _continueWithGoogle,
                        icon: _isSigningIn
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.g_mobiledata, size: 26),
                        label: Text(
                          _isSigningIn ? 'Signing in…' : 'Continue with Google',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Row(
                      children: [
                        Expanded(child: Divider()),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            'or sign in with email',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.stoneGrey,
                            ),
                          ),
                        ),
                        Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _password,
                      obscureText: !_showPassword,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) =>
                          _isSigningIn ? null : _signInWithEmail(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          tooltip: _showPassword
                              ? 'Hide password'
                              : 'Show password',
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _isSigningIn ? null : _signInWithEmail,
                        child: const Text('Sign in with email'),
                      ),
                    ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        TextButton(
                          onPressed: () =>
                              openExternal(context, SiteLinks.signIn),
                          child: const Text('Forgot password?'),
                        ),
                        TextButton(
                          onPressed: () =>
                              openExternal(context, SiteLinks.register),
                          child: const Text('New? Create an account'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'By continuing you agree to our ',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.stoneGrey,
                          ),
                        ),
                        _InlineLink(
                          label: 'Terms of Use',
                          onTap: () => openExternal(context, SiteLinks.terms),
                        ),
                        const Text(
                          ' and ',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.stoneGrey,
                          ),
                        ),
                        _InlineLink(
                          label: 'Privacy Policy',
                          onTap: () => openExternal(context, SiteLinks.privacy),
                        ),
                        const Text(
                          '.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.stoneGrey,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _isSigningIn
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const PartnerEntryScreen(),
                              ),
                            ),
                      child: const Text(
                        'Are you a guide or tour operator? Partner with us',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Underlined text link sized for a 48dp tap target.
class _InlineLink extends StatelessWidget {
  const _InlineLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.himalayanGreen,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-bleed photo with the title/tagline overlaid on a gradient scrim —
/// reuses a real, already-approved itinerary cover photo rather than the
/// flat icon tile this screen used to show. Falls back to the icon tile
/// while the photo loads, if there isn't one yet, or if it fails to load.
class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.photoUrl});

  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(32),
        bottomRight: Radius.circular(32),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photoUrl != null && photoUrl!.isNotEmpty)
            Image.network(
              photoUrl!,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : const _FallbackBackdrop(),
              errorBuilder: (context, error, stackTrace) =>
                  const _FallbackBackdrop(),
            )
          else
            const _FallbackBackdrop(),
          // Scrim so white title text stays legible over any photo.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black54],
                stops: [0.3, 1.0],
              ),
            ),
          ),
          Positioned(
            left: 28,
            right: 28,
            bottom: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Journey in Bhutan',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Curated Bhutan itineraries with local guides and '
                  'operators our team has checked.',
                  style: TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FallbackBackdrop extends StatelessWidget {
  const _FallbackBackdrop();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.himalayanGreenLight, AppColors.himalayanGreenDark],
        ),
      ),
      // The bundled Tiger's Nest photo, so the screen never shows a
      // placeholder icon while the live photo loads or when it can't.
      child: Image.asset('assets/images/tigers_nest.jpg', fit: BoxFit.cover),
    );
  }
}
