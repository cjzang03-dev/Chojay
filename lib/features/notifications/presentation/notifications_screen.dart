import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/widgets/error_state.dart';
import '../data/notifications_providers.dart';
import '../domain/app_notification.dart';

import 'package:chojay/core/utils/friendly_error.dart';

/// Where tapping a notification should take you; the home shells listen for
/// it and switch tab. 'chat' or 'bookings'.
final notificationDestinationProvider = StateProvider<String?>((ref) => null);

String? destinationFor(AppNotification n) {
  final text = '${n.title} ${n.message}'.toLowerCase();
  if (n.type == 'message' || text.startsWith('new message')) return 'chat';
  if (RegExp(r'booking|your guide|guiding|trip|cancelled').hasMatch(text)) return 'bookings';
  return null;
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () =>
                ref.read(notificationsProvider.notifier).markAllAsRead(),
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: notificationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => ErrorState(
          message: friendlyError(error),
          onRetry: () => ref.invalidate(notificationsProvider),
        ),
        data: (notifications) {
          if (notifications.isEmpty) {
            return const ComingSoon(
              icon: Icons.notifications_none_rounded,
              title: 'Nothing here yet',
              message:
                  'Booking updates and approvals will show up here. Messages are in Chat.',
            );
          }
          return ListView.separated(
            itemCount: notifications.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final notification = notifications[index];
              return _NotificationTile(
                notification: notification,
                onTap: () {
                  if (!notification.isRead) {
                    ref
                        .read(notificationsProvider.notifier)
                        .markAsRead(notification.id);
                  }
                  // Open what it's about: the chat, or the trips/bookings tab.
                  final dest = destinationFor(notification);
                  if (dest != null) {
                    ref.read(notificationDestinationProvider.notifier).state = dest;
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (notification.type) {
      'success' => (Icons.check_circle_rounded, AppColors.himalayanGreen),
      'error' => (Icons.error_rounded, AppColors.errorRed),
      'message' => (Icons.chat_bubble_rounded, AppColors.goldText),
      _ => (Icons.notifications_rounded, AppColors.stoneGrey),
    };

    // tileColor, not a coloured box around the tile: that hid the tap ripple.
    return ListTile(
      onTap: onTap,
      tileColor: notification.isRead
          ? null
          : AppColors.himalayanGreen.withValues(alpha: 0.04),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        notification.title,
        style: TextStyle(
          fontWeight: notification.isRead ? FontWeight.w500 : FontWeight.w700,
        ),
      ),
      subtitle: Text(
        notification.message,
        style: TextStyle(color: AppColors.stoneGrey),
      ),
      trailing: notification.isRead
          ? null
          : Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.goldText,
                shape: BoxShape.circle,
              ),
            ),
    );
  }
}
