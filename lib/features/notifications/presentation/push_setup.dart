import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_providers.dart';
import '../data/push_service.dart';
import 'notifications_screen.dart';

/// Watched by the app root. Saves this phone for notifications whenever
/// someone is signed in, and sends a tapped notification to the right tab
/// (Chat, or My trips / Bookings) through [notificationDestinationProvider].
final pushSetupProvider = Provider<void>((ref) {
  if (!PushService.supported) return;

  ref.listen<bool>(isSignedInProvider, (_, signedIn) {
    if (signedIn) PushService.registerForCurrentUser();
  }, fireImmediately: true);

  void open(RemoteMessage message) {
    final destination = PushService.destinationOf(message);
    if (destination != null) {
      ref.read(notificationDestinationProvider.notifier).state = destination;
    }
  }

  final sub = PushService.onOpened.listen(open);
  ref.onDispose(sub.cancel);
  PushService.initialMessage().then((m) {
    if (m != null) open(m);
  });
});
