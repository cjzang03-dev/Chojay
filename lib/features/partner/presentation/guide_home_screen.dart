import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/friendly_error.dart';
import '../../auth/data/auth_providers.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_thread_screen.dart';
import '../../help/presentation/app_tour.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../data/partner_providers.dart';
import '../data/partner_repository.dart';
import '../data/team_repository.dart';

/// A guide's first tab: which operator they work with (and whether the
/// operator has accepted them yet), their verification, and their trips.
/// Guides work through their operator, so they don't apply to itineraries.
class GuideHomeScreen extends ConsumerWidget {
  const GuideHomeScreen({super.key, required this.onOpenBookings});

  /// Switches the bottom menu to Bookings.
  final VoidCallback onOpenBookings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final operatorsAsync = ref.watch(myOperatorsProvider);
    // Invitations from operators, which the guide accepts here.
    final invites = (ref.watch(myTeamLinksProvider).valueOrNull ?? const <MyTeamLink>[]).where((l) => l.awaitsMe).toList();
    final bookings = ref.watch(incomingBookingsProvider).valueOrNull ?? const [];
    final myTrips = bookings.where((b) => b.assignedToMe && b.status != 'cancelled' && b.status != 'declined').toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Home'),
        actions: [KeyedSubtree(key: AppTour.bellKey, child: const NotificationBell())],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(myOperatorsProvider);
          ref.invalidate(myTeamLinksProvider);
          ref.invalidate(incomingBookingsProvider);
          await ref.read(myOperatorsProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text('Kuzuzangpo${profile?.fullName != null ? ', ${profile!.fullName!.split(' ').first}' : ''}',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.md),
            if (profile?.verificationStatus != null && profile!.verificationStatus != 'approved')
              _InfoCard(
                icon: Icons.hourglass_top_rounded,
                color: AppColors.goldText,
                title: profile.verificationStatus == 'rejected' ? 'Licence not approved' : 'Licence being checked',
                body: profile.verificationStatus == 'rejected'
                    ? 'Our team couldn\'t approve your guide licence. Check the reason and upload it again on the website.'
                    : 'Our team checks your guide licence, usually within 24 hours. You\'ll get a notification.',
              ),
            const _SectionLabel('MY OPERATOR'),
            operatorsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text(friendlyError(e), style: const TextStyle(color: AppColors.errorRed)),
              data: (links) {
                final inviteIds = invites.map((i) => i.operatorId).toSet();
                final mine = links.where((l) => !inviteIds.contains(l.operatorId)).toList();
                return Column(
                  children: [
                    for (final invite in invites) _InviteCard(invite: invite),
                    for (final link in mine) _OperatorCard(link: link),
                    // Not on a team and not waiting on one: join with a code.
                    if (mine.isEmpty && invites.isEmpty) const _JoinCard(),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.md),
            const _SectionLabel('MY TRIPS'),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.calendar_month_outlined, color: AppColors.himalayanGreen),
                title: Text(myTrips.isEmpty
                    ? 'No trips assigned yet'
                    : '${myTrips.length} trip${myTrips.length == 1 ? '' : 's'} assigned to you'),
                subtitle: const Text('Your operator puts you on trips. You\'ll get a notification each time.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onOpenBookings,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OperatorCard extends ConsumerStatefulWidget {
  const _OperatorCard({required this.link});
  final GuideOperatorLink link;

  @override
  ConsumerState<_OperatorCard> createState() => _OperatorCardState();
}

class _OperatorCardState extends ConsumerState<_OperatorCard> {
  bool _opening = false;

  Future<void> _message() async {
    setState(() => _opening = true);
    try {
      final id = await ref.read(chatRepositoryProvider).startOrGetConversation(widget.link.operatorId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatThreadScreen(
          conversationId: id,
          otherUserId: widget.link.operatorId,
          otherDisplayName: widget.link.operatorName,
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t open chat. ${friendlyError(e)}')));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.business_center_rounded, color: AppColors.himalayanGreen),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(link.operatorName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              link.isActive
                  ? 'You\'re part of their team. They can put you on trips.'
                  : 'Waiting for them to accept you. They do this under Guides in the app, or on the website.',
              style: TextStyle(color: link.isActive ? AppColors.success : AppColors.goldText),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _opening ? null : _message,
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('Message'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An operator invited this guide: accept or decline.
class _InviteCard extends ConsumerStatefulWidget {
  const _InviteCard({required this.invite});
  final MyTeamLink invite;
  @override
  ConsumerState<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends ConsumerState<_InviteCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(myTeamLinksProvider);
      ref.invalidate(myOperatorsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = widget.invite;
    final repo = ref.read(teamRepositoryProvider);
    final myName = ref.watch(currentProfileProvider).valueOrNull?.fullName ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.mail_outline_rounded, color: AppColors.himalayanGreen),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text('${invite.operatorName} invited you', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              ],
            ),
            const SizedBox(height: 6),
            const Text('Join their team so they can put you on trips.', style: TextStyle(color: AppColors.stoneGrey)),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                FilledButton(
                  onPressed: _busy ? null : () => _run(() => repo.acceptInvite(invite, myName), 'You joined ${invite.operatorName}'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    child: const Text('Accept'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _run(() => repo.removeLink(invite.relationId), 'Invitation declined'),
                  child: const Text('Decline', style: TextStyle(color: AppColors.errorRed)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Not on a team yet: enter the operator's code to ask to join.
class _JoinCard extends ConsumerStatefulWidget {
  const _JoinCard();
  @override
  ConsumerState<_JoinCard> createState() => _JoinCardState();
}

class _JoinCardState extends ConsumerState<_JoinCard> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    setState(() => _busy = true);
    try {
      final myName = ref.read(currentProfileProvider).valueOrNull?.fullName ?? '';
      final operator = await ref.read(teamRepositoryProvider).joinByCode(_code.text, myName);
      ref.invalidate(myOperatorsProvider);
      ref.invalidate(myTeamLinksProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Request sent to $operator. They\'ll accept you under Guides.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Join an operator', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text(
              'Bookings come to you through your operator. Ask them for their operator code and enter it here.',
              style: TextStyle(color: AppColors.stoneGrey, height: 1.4),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(hintText: 'Operator code', isDense: true),
                    onSubmitted: (_) => _busy ? null : _join(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(
                  onPressed: _busy ? null : _join,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                  child: Text(_busy ? 'Sending...' : 'Join'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.color, required this.title, required this.body});
  final IconData icon;
  final Color color;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(body, style: const TextStyle(color: AppColors.stoneGrey, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(text,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: AppColors.stoneGrey)),
    );
  }
}
