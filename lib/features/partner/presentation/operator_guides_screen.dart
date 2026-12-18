import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/error_state.dart';
import '../../auth/data/auth_providers.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_thread_screen.dart';
import '../data/partner_providers.dart';
import '../data/team_repository.dart';

/// The operator's team, as on the website's "My Guides": the code guides use
/// to join, guides waiting to be accepted, and the guides on the team.
class OperatorGuidesScreen extends ConsumerWidget {
  const OperatorGuidesScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(myTeamProvider);
    ref.invalidate(operatorCodeProvider);
    ref.invalidate(teamGuidesProvider);
    await ref.read(myTeamProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teamAsync = ref.watch(myTeamProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Guides')),
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            const _CodeCard(),
            const SizedBox(height: AppSpacing.lg),
            teamAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => SizedBox(
                height: 300,
                child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(myTeamProvider)),
              ),
              data: (team) {
                final waiting = team.where((m) => m.awaitsMe).toList();
                final active = team.where((m) => m.isActive).toList();
                final invited = team.where((m) => m.status == 'pending' && m.invitedBy == 'agency').toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (waiting.isNotEmpty) ...[
                      _Label('WANT TO JOIN (${waiting.length})'),
                      for (final m in waiting) _MemberCard(member: m),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    _Label('YOUR TEAM (${active.length})'),
                    if (active.isEmpty)
                      const _Empty(
                        'No guides yet. Share your operator code above: guides enter it in the app or on '
                        'the website, and you accept them here.',
                      )
                    else
                      for (final m in active) _MemberCard(member: m),
                    if (invited.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      _Label('INVITED, WAITING FOR THEM (${invited.length})'),
                      for (final m in invited) _MemberCard(member: m),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}

class _CodeCard extends ConsumerStatefulWidget {
  const _CodeCard();
  @override
  ConsumerState<_CodeCard> createState() => _CodeCardState();
}

class _CodeCardState extends ConsumerState<_CodeCard> {
  bool _busy = false;

  Future<void> _newCode(bool hasCode) async {
    if (hasCode) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Make a new code?'),
          content: const Text('Your current code will stop working. Guides already on your team stay on it.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('New code')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(teamRepositoryProvider).newOperatorCode();
      ref.invalidate(operatorCodeProvider);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = ref.watch(operatorCodeProvider).valueOrNull;
    final hasCode = code != null && code.trim().isNotEmpty;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('YOUR OPERATOR CODE',
                style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: AppColors.himalayanGreen)),
            const SizedBox(height: 4),
            Text('Guides enter this code to ask to join your team.', style: TextStyle(color: AppColors.stoneGrey)),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    hasCode ? code : 'No code yet',
                    style: TextStyle(
                      fontSize: hasCode ? 26 : 16,
                      letterSpacing: hasCode ? 4 : 0,
                      fontWeight: FontWeight.w700,
                      color: hasCode ? AppColors.himalayanGreen : AppColors.stoneGrey,
                    ),
                  ),
                ),
                if (hasCode)
                  IconButton(
                    tooltip: 'Copy code',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copied')));
                      }
                    },
                  ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : () => _newCode(hasCode),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(_busy ? 'Making a code...' : hasCode ? 'Make a new code' : 'Make a code'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberCard extends ConsumerStatefulWidget {
  const _MemberCard({required this.member});
  final TeamMember member;
  @override
  ConsumerState<_MemberCard> createState() => _MemberCardState();
}

class _MemberCardState extends ConsumerState<_MemberCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(myTeamProvider);
      ref.invalidate(teamGuidesProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _message() async {
    final m = widget.member;
    try {
      final id = await ref.read(chatRepositoryProvider).startOrGetConversation(m.guideId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatThreadScreen(conversationId: id, otherUserId: m.guideId, otherDisplayName: m.name),
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final repo = ref.read(teamRepositoryProvider);
    final myName = ref.watch(currentProfileProvider).valueOrNull?.fullName ?? 'Your operator';
    final subtitle = m.isActive
        ? (m.joinedAt != null ? 'On your team since ${formatDate(m.joinedAt!)}' : 'On your team')
        : m.awaitsMe
            ? 'Used your operator code'
            : 'You invited them';
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.himalayanGreen,
                  foregroundColor: Colors.white,
                  child: Text(m.name.isEmpty ? 'G' : m.name[0].toUpperCase()),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      Text(subtitle, style: TextStyle(color: AppColors.stoneGrey, fontSize: 12.5)),
                    ],
                  ),
                ),
                if (m.isActive)
                  IconButton(tooltip: 'Message ${m.name}', icon: const Icon(Icons.chat_bubble_outline), onPressed: _message),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                if (m.awaitsMe)
                  FilledButton(
                    onPressed: _busy ? null : () => _run(() => repo.acceptGuide(m, myName), '${m.name} is on your team'),
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    child: const Text('Accept'),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final (title, body, yes, done) = m.isActive
                              ? ('Remove ${m.name}?', 'They won\'t be able to be put on your trips any more.', 'Remove', 'Removed from your team')
                              : m.awaitsMe
                                  ? ('Decline ${m.name}?', 'They can ask again with your code later.', 'Decline', 'Request declined')
                                  : ('Cancel the invitation?', '${m.name} won\'t be able to accept it.', 'Cancel invitation', 'Invitation cancelled');
                          if (await _confirm(title, body, yes)) await _run(() => repo.removeLink(m.relationId), done);
                        },
                  child: Text(m.isActive ? 'Remove' : m.awaitsMe ? 'Decline' : 'Cancel invitation',
                      style: const TextStyle(color: AppColors.errorRed)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Text(text, style: TextStyle(fontSize: 11.5, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: AppColors.stoneGrey)),
      );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(text, style: TextStyle(color: AppColors.stoneGrey, height: 1.45)),
      );
}
