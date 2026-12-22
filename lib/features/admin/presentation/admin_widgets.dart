import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Small building blocks shared by the admin screens.

class AdminLabel extends StatelessWidget {
  const AdminLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm, top: AppSpacing.xs),
        child: Text(text,
            style: const TextStyle(fontSize: 12, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: AppColors.stoneGrey)),
      );
}

class AdminEmpty extends StatelessWidget {
  const AdminEmpty({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl, horizontal: AppSpacing.md),
        child: Column(
          children: [
            Icon(icon, size: 40, color: AppColors.stoneGreyLight),
            const SizedBox(height: AppSpacing.sm),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.stoneGrey, height: 1.4)),
          ],
        ),
      );
}

/// One line of detail inside a card: a small icon and text.
class AdminDetail extends StatelessWidget {
  const AdminDetail(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: AppColors.stoneGrey),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: const TextStyle(color: AppColors.stoneGrey, fontSize: 13.5, height: 1.35))),
          ],
        ),
      );
}

/// A row of action buttons that wraps on narrow phones.
class AdminActions extends StatelessWidget {
  const AdminActions({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.xs, children: children),
      );
}

ButtonStyle adminPrimary() => FilledButton.styleFrom(minimumSize: const Size(0, 42));
ButtonStyle adminSecondary() => OutlinedButton.styleFrom(minimumSize: const Size(0, 42));

/// "Are you sure?" with a clear action word.
Future<bool> adminConfirm(BuildContext context, {required String title, required String body, required String action}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
      ],
    ),
  );
  return ok == true;
}

/// Asks for a reason (sent to the person), or null if cancelled.
Future<String?> adminAskReason(BuildContext context, {required String title, required String hint}) async {
  final controller = TextEditingController();
  final reason = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          maxLength: 300,
          decoration: InputDecoration(hintText: hint),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
            onPressed: controller.text.trim().isEmpty ? null : () => Navigator.pop(c, controller.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return reason;
}

void adminSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
