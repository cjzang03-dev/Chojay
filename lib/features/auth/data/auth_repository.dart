import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client.dart';
import '../../notifications/data/push_service.dart';

/// The two ways someone can complete Google sign-in in this app: the
/// invisible-default tourist path (main app experience) and the separate
/// "Partner with us" path for guides/operators. Both use the same Google
/// credential; only the `profiles.user_type` written afterwards differs.
enum SignupIntent { tourist, guide, operator }

class AuthRepository {
  /// Native sign-in uses this exact redirect URI with Supabase, and only
  /// the scheme portion (below) with flutter_web_auth_2 — both must still
  /// be in Supabase's Authentication > URL Configuration > Redirect URLs
  /// allow-list, same as before.
  static const _nativeRedirectUri = 'com.journeyinbhutan.app://login-callback';
  static const _nativeCallbackScheme = 'com.journeyinbhutan.app';

  /// Survives the full-page reload that web's OAuth redirect causes, so
  /// [AuthBootstrap] can tell which role a brand-new web sign-in was for
  /// once the session lands back in a fresh app instance. Native doesn't
  /// need this to survive anything — signInWithGoogle awaits the whole
  /// flow — but reads it back the same way for one code path.
  static const _pendingIntentKey = 'pending_signup_intent';

  Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;

  User? get currentUser => supabase.auth.currentUser;

  /// Signs in with Google.
  ///
  /// [intent] controls the `user_type` written for a brand-new profile only.
  /// Tourist is the invisible default for the main app flow; guide/operator
  /// is only reachable from the separate "Partner with us" entry point.
  /// An existing profile's `user_type` is never overwritten here — that
  /// value is owned by admin approval / the website's identity checks.
  Future<void> signInWithGoogle(SignupIntent intent) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingIntentKey, intent.name);

    if (kIsWeb) {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        // Without this, Supabase redirects back to the project's Site URL
        // instead of wherever this app is actually running — on a dev
        // build (flutter run -d chrome, a random port each run) that sends
        // the browser to the marketing site, not back to the app. Web uses
        // a full-page redirect, which tears this app instance down before
        // this call's future even resolves — profile bootstrap happens in
        // AuthBootstrap's signed-in listener once the session lands back
        // in the fresh app instance after the round trip.
        redirectTo: Uri.base.toString(),
      );
      return;
    }

    // Native: open the OAuth URL in a Custom Tab (Android) / ASWebAuthentication
    // Session (iOS) via flutter_web_auth_2, rather than Supabase's own
    // signInWithOAuth + an external-browser handoff. That approach left at
    // least one real device stuck on a black screen after returning from
    // the browser — a known class of Android task/activity bug with a
    // separate deep-link Intent resolving back into the app. This way, the
    // same call that opens the browser owns and closes it, with no
    // separate Intent step to go wrong.
    final oauthUrl = await supabase.auth.getOAuthSignInUrl(
      provider: OAuthProvider.google,
      redirectTo: _nativeRedirectUri,
    );
    final result = await FlutterWebAuth2.authenticate(
      url: oauthUrl.url,
      callbackUrlScheme: _nativeCallbackScheme,
    );
    await supabase.auth.getSessionFromUrl(Uri.parse(result));
  }

  /// Reads back the intent recorded before the most recent sign-in attempt
  /// and clears it, so a later sign-in never reuses a stale value. Defaults
  /// to [SignupIntent.tourist] if nothing was recorded (e.g. an existing
  /// session restored on app start, not a fresh sign-in).
  Future<SignupIntent> consumePendingIntent() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingIntentKey);
    await prefs.remove(_pendingIntentKey);
    return SignupIntent.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => SignupIntent.tourist,
    );
  }

  /// Creates a `profiles` row for a first-time sign-in. No-ops if one
  /// already exists, so returning operators/guides/tourists are unaffected.
  Future<void> ensureProfile(SignupIntent intent) async {
    final user = currentUser;
    if (user == null) return;

    final existing = await supabase
        .from('profiles')
        .select('id')
        .eq('id', user.id)
        .maybeSingle();
    if (existing != null) return;

    // Mirrors the website's setup-profile upsert (verified against
    // cjzang03-dev/taledesti-quest): tourists start 'active' and are only
    // gated at first booking, while guides/operators start 'pending' until
    // admin approval. Every profile also gets verification_status:
    // 'pending' there, so we set the same here rather than leaving it null
    // — website logic (and the admin verification queue) checks this field.
    // Someone who registered on the website as a guide or operator has that
    // choice saved on their login (user_type in the sign-up metadata). Use it
    // when the app has no choice of its own, so they aren't made a tourist.
    final metaType = user.userMetadata?['user_type'];
    final userType = intent != SignupIntent.tourist
        ? intent.name
        : (metaType == 'guide' || metaType == 'operator' ? metaType as String : 'tourist');

    await supabase.from('profiles').insert({
      'id': user.id,
      'email': user.email,
      'full_name': user.userMetadata?['full_name'] ??
          user.userMetadata?['name'] ??
          '',
      'user_type': userType,
      'status': userType == 'tourist' ? 'active' : 'pending',
      'verification_status': 'pending',
    });
  }

  /// Lets a tourist fill in the profile fields the website's own
  /// setup-profile form already writes (full_name/phone/country/bio) —
  /// only the ones relevant to a tourist, not the guide/operator-only ones
  /// (license_number, agency_code, etc).
  Future<void> updateProfile({
    required String fullName,
    String? phone,
    String? country,
    String? bio,
  }) async {
    final user = currentUser;
    if (user == null) return;
    final saved = await supabase.from('profiles').update({
      'full_name': fullName,
      'phone': phone,
      'country': country,
      'bio': bio,
    }).eq('id', user.id).select('user_type') as List;

    // Operators and guides also have a public listing travellers see: keep
    // its name and description in step (only those — not its approval).
    final type = saved.isEmpty ? null : saved.first['user_type'];
    if (type == 'operator') {
      await supabase.from('agency_listings').update({
        'full_name': fullName,
        'description': bio,
        'phone': phone,
      }).eq('profile_id', user.id);
    } else if (type == 'guide') {
      await supabase.from('guide_listings').update({
        'full_name': fullName,
        'bio': bio,
      }).eq('user_id', user.id);
    }
  }

  /// For accounts created on the website with an email and password. New
  /// email accounts are made on the website (it verifies the address with a
  /// code); the app signs them in.
  Future<void> signInWithEmail(String email, String password) async {
    await supabase.auth.signInWithPassword(email: email.trim(), password: password);
  }

  Future<void> signOut() async {
    // Stop this phone getting this account's notifications first, while
    // still signed in (the database only lets you remove your own phone).
    await PushService.unregister();
    await supabase.auth.signOut();
  }
}
