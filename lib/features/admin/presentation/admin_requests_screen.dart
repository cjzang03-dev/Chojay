import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/error_state.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_thread_screen.dart';
import '../data/admin_repository.dart';
import 'admin_widgets.dart';

/// Trip requests from travellers that are still open.
class AdminRequestsScreen extends ConsumerWidget {
  const AdminRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(openRequestsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Trip requests')),
      body: RefreshIndicator(
        onRefresh: () async => refreshAdmin(ref),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            const Text(
              'Travellers asking us to plan a trip, or wanting an itinerary that has no operator yet. '
              'Message them, then build their package on the website or decline.',
              style: TextStyle(color: AppColors.stoneGrey, height: 1.4),
            ),
            const SizedBox(height: AppSpacing.md),
            ...async.when(
              loading: () => [const Padding(padding: EdgeInsets.all(AppSpacing.xl), child: Center(child: CircularProgressIndicator()))],
              error: (e, _) => [SizedBox(height: 300, child: ErrorState(message: friendlyError(e), onRetry: () => refreshAdmin(ref)))],
              data: (items) => items.isEmpty
                  ? [const AdminEmpty(icon: Icons.inbox_outlined, text: 'No open trip requests.')]
                  : [for (final r in items) Padding(padding: const EdgeInsets.only(bottom: AppSpacing.md), child: _RequestCard(request: r))],
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.request});
  final TripRequest request;
  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _busy = false;

  Future<void> _message() async {
    final r = widget.request;
    setState(() => _busy = true);
    try {
      final id = await ref.read(chatRepositoryProvider).startOrGetConversation(r.touristId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatThreadScreen(conversationId: id, otherUserId: r.touristId, otherDisplayName: r.touristName),
      ));
    } catch (e) {
      if (mounted) adminSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      adminSnack(context, done);
      refreshAdmin(ref);
    } catch (e) {
      if (mounted) adminSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    final r = widget.request;
    if (!await adminConfirm(context,
        title: 'Decline this request?',
        body: '${r.touristName} will be told we couldn\'t put a package together this time.',
        action: 'Decline')) {
      return;
    }
    await _act(() => ref.read(adminRepositoryProvider).declineRequest(r), 'Request declined. ${r.touristName} was told.');
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final inProgress = r.status == 'in_progress';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                if (inProgress)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: AppColors.mist, borderRadius: BorderRadius.circular(100)),
                    child: const Text('Working on it', style: TextStyle(fontSize: 11.5, color: AppColors.goldText, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
            AdminDetail(Icons.person_outline, 'From ${r.touristName}'),
            if (r.createdAt != null) AdminDetail(Icons.schedule, 'Sent ${formatDate(r.createdAt!)}'),
            if (r.preferredDates != null) AdminDetail(Icons.event_outlined, r.preferredDates!),
            if (r.groupSize != null) AdminDetail(Icons.group_outlined, '${r.groupSize} ${r.groupSize == 1 ? 'person' : 'people'}'),
            if (r.budget != null) AdminDetail(Icons.sell_outlined, 'Budget: ${r.budget}'),
            if (r.travelStyle != null) AdminDetail(Icons.hiking, 'Style: ${r.travelStyle}'),
            if (r.foodPreference != null) AdminDetail(Icons.restaurant_outlined, 'Food: ${r.foodPreference}'),
            if (r.guidePreference != null) AdminDetail(Icons.record_voice_over_outlined, 'Guide: ${r.guidePreference}'),
            if (r.notes != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(color: AppColors.mist.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(8)),
                child: Text(r.notes!, style: const TextStyle(height: 1.4)),
              ),
            ],
            AdminActions(children: [
              FilledButton.icon(
                style: adminPrimary(),
                onPressed: _busy ? null : _message,
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('Message'),
              ),
              if (!inProgress)
                OutlinedButton(
                  style: adminSecondary(),
                  onPressed: _busy
                      ? null
                      : () => _act(() => ref.read(adminRepositoryProvider).markInProgress(r), 'Marked as working on it.'),
                  child: const Text('Working on it'),
                ),
              OutlinedButton(style: adminSecondary(), onPressed: _busy ? null : _decline, child: const Text('Decline')),
            ]),
          ],
        ),
      ),
    );
  }
}

// ── Feedback and contact form (opened from Home) ────────────────────────────

class AdminFeedbackScreen extends ConsumerWidget {
  const AdminFeedbackScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminFeedbackProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Feedback')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(adminFeedbackProvider),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: async.when(
            loading: () => [const Padding(padding: EdgeInsets.all(AppSpacing.xl), child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [SizedBox(height: 300, child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(adminFeedbackProvider)))],
            data: (items) => items.isEmpty
                ? [const AdminEmpty(icon: Icons.lightbulb_outline, text: 'No feedback yet.')]
                : [
                    for (final f in items)
                      Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(f.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  if (f.userType != null) Text(_role(f.userType!), style: const TextStyle(color: AppColors.stoneGrey, fontSize: 12.5)),
                                  if (f.category != null) _Chip(_category(f.category!)),
                                ],
                              ),
                              if (f.createdAt != null)
                                Text(formatDate(f.createdAt!), style: const TextStyle(color: AppColors.stoneGrey, fontSize: 12)),
                              const SizedBox(height: AppSpacing.xs),
                              Text(f.message, style: const TextStyle(height: 1.4)),
                            ],
                          ),
                        ),
                      ),
                  ],
          ),
        ),
      ),
    );
  }

  static String _role(String t) => switch (t) {
        'tourist' => 'Traveller',
        'operator' => 'Operator',
        'guide' => 'Guide',
        _ => t,
      };

  static String _category(String c) => switch (c) {
        'bug' => 'Problem',
        'idea' => 'Idea',
        'payment' => 'Payment',
        _ => c[0].toUpperCase() + c.substring(1),
      };
}

class AdminContactScreen extends ConsumerWidget {
  const AdminContactScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminContactProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Contact messages')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(adminContactProvider),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: async.when(
            loading: () => [const Padding(padding: EdgeInsets.all(AppSpacing.xl), child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [SizedBox(height: 300, child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(adminContactProvider)))],
            data: (items) => items.isEmpty
                ? [const AdminEmpty(icon: Icons.mail_outline, text: 'No messages from the contact form yet.')]
                : [
                    for (final m in items)
                      Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              if (m.createdAt != null)
                                Text(formatDate(m.createdAt!), style: const TextStyle(color: AppColors.stoneGrey, fontSize: 12)),
                              const SizedBox(height: AppSpacing.xs),
                              Text(m.message, style: const TextStyle(height: 1.4)),
                              if (m.email != null)
                                AdminActions(children: [
                                  OutlinedButton.icon(
                                    style: adminSecondary(),
                                    onPressed: () => openExternal(context, 'mailto:${m.email}?subject=${Uri.encodeComponent('Re: your message to Journey in Bhutan')}'),
                                    icon: const Icon(Icons.reply, size: 18),
                                    label: Text('Reply to ${m.email}', overflow: TextOverflow.ellipsis),
                                  ),
                                ]),
                            ],
                          ),
                        ),
                      ),
                  ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: AppColors.mist, borderRadius: BorderRadius.circular(100)),
        child: Text(text, style: const TextStyle(fontSize: 11.5, color: AppColors.himalayanGreen, fontWeight: FontWeight.w700)),
      );
}
