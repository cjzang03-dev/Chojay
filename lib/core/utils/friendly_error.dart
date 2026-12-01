import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns an exception into a sentence a traveller can act on, instead of
/// showing raw text like "TypeError: ... is not a subtype of ...". The
/// technical detail still goes to the debug log.
String friendlyError(Object error) {
  debugPrint('friendlyError: $error');

  if (error is PostgrestException) {
    // The database's own guards (see RUN_THIS_security_and_app_features.sql)
    // raise messages written for people, e.g. "You can't book yourself".
    final ownGuard =
        error.code == '42501' &&
        error.message.isNotEmpty &&
        !error.message.contains('row-level security') &&
        !error.message.startsWith('permission denied');
    if (ownGuard) return error.message;
    if (error.code == '42501') return 'You don\'t have permission to do that.';
    if (error.code == '23505') return 'That\'s already been saved.';
    return 'Something went wrong. Please try again.';
  }
  if (error is AuthException) return error.message;
  if (error is TimeoutException ||
      error is http.ClientException ||
      _looksOffline(error)) {
    return 'Check your internet connection and try again.';
  }
  return 'Something went wrong. Please try again.';
}

bool _looksOffline(Object error) {
  final text = error.toString();
  return text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('Connection refused') ||
      text.contains('Network is unreachable') ||
      text.contains('XMLHttpRequest error');
}
