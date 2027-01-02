import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/supabase_client.dart';

/// Phone notifications (the pop-ups on the phone's screen, even when the app
/// is closed), delivered by Firebase Cloud Messaging.
///
/// How it fits together:
///  * When someone signs in, the app asks to show notifications and saves
///    this phone's Firebase address ("token") against their account with
///    the database function `register_push_token` (RUN_THIS_23).
///  * When a notification is saved for them (a booking, a chat message...),
///    the database asks the website to deliver it; the website sends it to
///    the phones saved for that person only.
///  * Signing out removes this phone, so the next person to use it doesn't
///    get the previous person's notifications.
class PushService {
  PushService._();

  /// Android only for now. The web build (used for testing) and iPhone
  /// (needs an Apple account set up first) skip it.
  static bool get supported => !kIsWeb && Platform.isAndroid;

  // Uses Firebase's device "token" (getToken / onTokenRefresh / deleteToken).
  // firebase_messaging 17 marks these deprecated in favour of an opt-in
  // installation-ID API, but tokens are still the default on Android and
  // what the website's sender (FCM HTTP v1, `message.token`) expects.
  static bool _ready = false;
  static StreamSubscription<String>? _refreshSub;

  // These are this app's public Firebase settings (the same values as in
  // google-services.json, which ships inside every copy of the app). They
  // identify the app to Firebase; they are not secrets.
  static const _options = FirebaseOptions(
    apiKey: 'AIzaSyB5CWvXITmYvokkEFSho4gIYhYiZE0PYu4',
    appId: '1:1060930453748:android:6f96234269d26e9a489ea1',
    messagingSenderId: '1060930453748',
    projectId: 'journey-in-bhutan',
    storageBucket: 'journey-in-bhutan.firebasestorage.app',
  );

  /// Called once at start-up. Never throws: if Firebase can't start, the app
  /// simply works without phone notifications.
  static Future<void> init() async {
    if (!supported) return;
    try {
      await Firebase.initializeApp(options: _options);
      _ready = true;
    } catch (e) {
      debugPrint('Phone notifications unavailable: $e');
    }
  }

  /// Where a tapped phone notification should take the user: 'chat' or
  /// 'bookings' (or null for "just open the app").
  static String? destinationOf(RemoteMessage message) {
    final kind = message.data['kind'];
    return kind == 'chat' || kind == 'bookings' ? kind : null;
  }

  /// The notification that opened the app from closed, if any.
  static Future<RemoteMessage?> initialMessage() async {
    if (!_ready) return null;
    try {
      return await FirebaseMessaging.instance.getInitialMessage();
    } catch (_) {
      return null;
    }
  }

  /// Taps on notifications while the app was in the background.
  static Stream<RemoteMessage> get onOpened =>
      _ready ? FirebaseMessaging.onMessageOpenedApp : const Stream.empty();

  /// Ask permission (Android 13+ shows "Allow notifications?") and save this
  /// phone for the signed-in user. Safe to call repeatedly.
  static Future<void> registerForCurrentUser() async {
    if (!_ready || supabase.auth.currentUser == null) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await _save(token);
      // ignore: deprecated_member_use
      _refreshSub ??= messaging.onTokenRefresh.listen((t) => _save(t));
    } catch (e) {
      debugPrint('Could not register for phone notifications: $e');
    }
  }

  static Future<void> _save(String token) async {
    if (supabase.auth.currentUser == null) return;
    try {
      await supabase.rpc('register_push_token', params: {'p_token': token, 'p_platform': 'android'});
    } catch (e) {
      debugPrint('Could not save phone notification token: $e');
    }
  }

  /// Before signing out: forget this phone so it stops getting this
  /// account's notifications.
  static Future<void> unregister() async {
    if (!_ready) return;
    try {
      await _refreshSub?.cancel();
      _refreshSub = null;
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && supabase.auth.currentUser != null) {
        await supabase.rpc('unregister_push_token', params: {'p_token': token});
      }
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('Could not remove phone notification token: $e');
    }
  }
}
