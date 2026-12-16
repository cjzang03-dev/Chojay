import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Public pages on the website that the app links to, so legal text lives in
/// one place and can be updated without an app release.
class SiteLinks {
  const SiteLinks._();

  static const base = 'https://www.journeyinbhutan.com';
  static const terms = '$base/terms';
  static const privacy = '$base/privacy-policy';
  static const refund = '$base/refund-policy';
  static const deleteAccount = '$base/delete-account';
  static const admin = '$base/admin';
  static const uploadId = '$base/setup-profile';
  static const dashboard = '$base/dashboard';

  /// Website sign-in page; its "Forgot your password?" link sends a reset email.
  static const signIn = '$base/login?mode=signin';
  static const register = '$base/login';

  static const supportEmail = 'journeyinbhutan2026@gmail.com';
}

/// Opens [url] in the browser, with a snackbar if nothing can handle it.
Future<void> openExternal(BuildContext context, String url) async {
  final opened = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Couldn\'t open that page.')));
  }
}
