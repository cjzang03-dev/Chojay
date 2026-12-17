import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/widgets/error_state.dart';
import '../data/chat_providers.dart';
import '../domain/conversation.dart';
import 'chat_thread_screen.dart';
import 'package:chojay/core/utils/friendly_error.dart';

/// Direct-message inbox, reusing the website's existing conversations —
/// a message sent from the app shows up in the operator's website inbox
/// and vice versa.
class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversationsAsync = ref.watch(conversationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Chat')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(conversationsProvider.future),
        child: conversationsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => ListView(
            children: [
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.7,
                child: ErrorState(
                  message: friendlyError(error),
                  onRetry: () => ref.invalidate(conversationsProvider),
                ),
              ),
            ],
          ),
          data: (conversations) {
            if (conversations.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(
                    height: 500,
                    child: ComingSoon(
                      icon: Icons.chat_bubble_outline,
                      title: 'No messages yet',
                      message: 'Open an operator\'s page from Explore → '
                          'Operators and tap "Chat with this operator" to '
                          'ask a question.',
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              itemCount: conversations.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final conversation = conversations[index];
                return _ConversationTile(conversation: conversation);
              },
            );
          },
        ),
      ),
    );
  }
}

class _ConversationTile extends ConsumerWidget {
  const _ConversationTile({required this.conversation});

  final Conversation conversation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastMessage = conversation.lastMessage;
    final unread = conversation.unreadCount;
    final time = conversation.lastMessageAt;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: AppColors.himalayanGreen.withValues(alpha: 0.1),
        backgroundImage: conversation.otherPhotoUrl != null &&
                conversation.otherPhotoUrl!.isNotEmpty
            ? NetworkImage(conversation.otherPhotoUrl!)
            : null,
        child: conversation.otherPhotoUrl == null ||
                conversation.otherPhotoUrl!.isEmpty
            ? Icon(
                // Who the other person is: guide, operator, or a traveller.
                switch (conversation.otherUserType) {
                  'guide' => Icons.hiking_rounded,
                  'operator' => Icons.business_center_rounded,
                  _ => Icons.luggage_rounded,
                },
                color: AppColors.himalayanGreen,
              )
            : null,
      ),
      title: Text(conversation.otherDisplayName,
          style: TextStyle(fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w600)),
      subtitle: Text(
        lastMessage == null || lastMessage.isEmpty
            ? 'No messages yet'
            : lastMessage,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: unread > 0 ? AppColors.himalayanGreenDark : AppColors.stoneGrey,
          fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (time != null)
            Text(formatChatTime(time),
                style: TextStyle(
                  fontSize: 12,
                  color: unread > 0 ? AppColors.himalayanGreen : AppColors.stoneGrey,
                  fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.normal,
                )),
          if (unread > 0) ...[
            const SizedBox(height: 4),
            Badge(
              label: Text('$unread'),
              backgroundColor: AppColors.himalayanGreen,
            ),
          ],
        ],
      ),
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChatThreadScreen(
              conversationId: conversation.id,
              otherUserId: conversation.otherUserId,
              otherDisplayName: conversation.otherDisplayName,
            ),
          ),
        );
        // Opening a thread marks its messages read; refresh the counts.
        ref.invalidate(conversationsProvider);
      },
    );
  }
}
