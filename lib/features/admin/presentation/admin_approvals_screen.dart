import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/error_state.dart';
import '../../itineraries/presentation/itinerary_detail_screen.dart';
import '../data/admin_repository.dart';
import 'admin_document_viewer.dart';
import 'admin_widgets.dart';

/// Everything waiting for an admin decision: people to verify, packages
/// operators sent for review, and operators asking to run our itineraries.
/// Which Approvals section to show (0 people, 1 packages, 2 applications);
/// Home sets it when a count card is tapped.
final adminApprovalsTabProvider = StateProvider<int>((ref) => 0);

class AdminApprovalsScreen extends ConsumerStatefulWidget {
  const AdminApprovalsScreen({super.key});
  @override
  ConsumerState<AdminApprovalsScreen> createState() => _AdminApprovalsScreenState();
}

class _AdminApprovalsScreenState extends ConsumerState<AdminApprovalsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: 3, vsync: this, initialIndex: ref.read(adminApprovalsTabProvider));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(adminApprovalsTabProvider, (_, i) => _tabs.animateTo(i));
    final people = ref.watch(pendingPeopleProvider).valueOrNull?.length;
    final packages = ref.watch(pendingPackagesProvider).valueOrNull?.length;
    final apps = ref.watch(pendingApplicationsProvider).valueOrNull?.length;
    String label(String name, int? n) => (n == null || n == 0) ? name : '$name ($n)';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Approvals'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: label('People', people)),
            Tab(text: label('Packages', packages)),
            Tab(text: label('Applications', apps)),
          ],
        ),
      ),
      body: TabBarView(controller: _tabs, children: const [_PeopleList(), _PackagesList(), _ApplicationsList()]),
    );
  }
}

/// Pull-to-refresh list with loading, error and empty states.
class _AsyncList<T> extends ConsumerWidget {
  const _AsyncList({
    required this.provider,
    required this.emptyIcon,
    required this.emptyText,
    required this.intro,
    required this.itemBuilder,
  });

  final ProviderListenable<AsyncValue<List<T>>> provider;
  final IconData emptyIcon;
  final String emptyText;
  final String intro;
  final Widget Function(T item) itemBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(provider);
    return RefreshIndicator(
      onRefresh: () async => refreshAdmin(ref),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(intro, style: const TextStyle(color: AppColors.stoneGrey, height: 1.4)),
          const SizedBox(height: AppSpacing.md),
          ...async.when(
            loading: () => [const Padding(padding: EdgeInsets.all(AppSpacing.xl), child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [SizedBox(height: 300, child: ErrorState(message: friendlyError(e), onRetry: () => refreshAdmin(ref)))],
            data: (items) => items.isEmpty
                ? [AdminEmpty(icon: emptyIcon, text: emptyText)]
                : [for (final i in items) Padding(padding: const EdgeInsets.only(bottom: AppSpacing.md), child: itemBuilder(i))],
          ),
        ],
      ),
    );
  }
}

// ── People ───────────────────────────────────────────────────────────────────

class _PeopleList extends StatelessWidget {
  const _PeopleList();
  @override
  Widget build(BuildContext context) => _AsyncList<PendingPerson>(
        provider: pendingPeopleProvider,
        emptyIcon: Icons.verified_user_outlined,
        emptyText: 'No one is waiting for an ID check.',
        intro: 'Check each document, then approve or reject. Approving makes an operator or guide visible to travellers.',
        itemBuilder: (p) => _PersonCard(person: p),
      );
}

class _PersonCard extends ConsumerStatefulWidget {
  const _PersonCard({required this.person});
  final PendingPerson person;
  @override
  ConsumerState<_PersonCard> createState() => _PersonCardState();
}

class _PersonCardState extends ConsumerState<_PersonCard> {
  bool _busy = false;

  Future<void> _run(Future<String?> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      final warning = await action();
      if (!mounted) return;
      adminSnack(context, warning ?? done);
      refreshAdmin(ref);
    } catch (e) {
      if (mounted) adminSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _viewDocuments() async {
    setState(() => _busy = true);
    try {
      final files = await ref.read(adminRepositoryProvider).documentFiles(widget.person);
      if (!mounted) return;
      if (files.isEmpty) {
        adminSnack(context, 'No document uploaded yet.');
      } else {
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => AdminDocumentViewer(
            title: '${widget.person.name} · ${widget.person.documentLabel}',
            files: files,
          ),
        ));
      }
    } catch (e) {
      if (mounted) adminSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final p = widget.person;
    if (!await adminConfirm(context,
        title: 'Approve ${p.name}?',
        body: p.userType == 'operator' || p.userType == 'guide'
            ? 'They will be verified and their page will be visible to travellers.'
            : 'Their account will be marked as verified.',
        action: 'Approve')) {
      return;
    }
    await _run(() => ref.read(adminRepositoryProvider).approvePerson(p), '${p.name} approved and notified.');
  }

  Future<void> _reject() async {
    final p = widget.person;
    final reason = await adminAskReason(context,
        title: 'Reject ${p.name}?', hint: 'Reason they will see, e.g. the photo is blurry, please upload it again');
    if (reason == null) return;
    await _run(() async {
      await ref.read(adminRepositoryProvider).rejectPerson(p, reason);
      return null;
    }, '${p.name} rejected and told why.');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.mist,
                  child: Text(p.name.characters.first.toUpperCase(),
                      style: const TextStyle(color: AppColors.himalayanGreen, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(p.roleLabel, style: const TextStyle(color: AppColors.himalayanGreen, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            if (p.email != null) AdminDetail(Icons.mail_outline, p.email!),
            AdminDetail(Icons.badge_outlined, p.documentPath == null ? 'No document uploaded yet' : p.documentLabel),
            if (p.licenseNumber != null) AdminDetail(Icons.numbers, 'Licence no. ${p.licenseNumber}'),
            if (p.businessReg != null) AdminDetail(Icons.business_outlined, 'Business reg. ${p.businessReg}'),
            if (p.cidNumber != null) AdminDetail(Icons.credit_card, 'CID ${p.cidNumber}'),
            if (p.country != null) AdminDetail(Icons.public, p.country!),
            if (p.submittedAt != null) AdminDetail(Icons.schedule, 'Sent ${formatDate(p.submittedAt!)}'),
            AdminActions(children: [
              if (p.documentPath != null)
                OutlinedButton.icon(
                  style: adminSecondary(),
                  onPressed: _busy ? null : _viewDocuments,
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: Text(p.documentBackPath != null ? 'View both sides' : 'View document'),
                ),
              FilledButton(style: adminPrimary(), onPressed: _busy ? null : _approve, child: const Text('Approve')),
              OutlinedButton(style: adminSecondary(), onPressed: _busy ? null : _reject, child: const Text('Reject')),
            ]),
          ],
        ),
      ),
    );
  }
}

// ── Packages ─────────────────────────────────────────────────────────────────

class _PackagesList extends StatelessWidget {
  const _PackagesList();
  @override
  Widget build(BuildContext context) => _AsyncList<PendingPackage>(
        provider: pendingPackagesProvider,
        emptyIcon: Icons.card_travel_outlined,
        emptyText: 'No packages are waiting for review.',
        intro: 'Packages operators sent for review. Preview one, then publish it or send it back for changes.',
        itemBuilder: (p) => _PackageCard(pkg: p),
      );
}

class _PackageCard extends ConsumerStatefulWidget {
  const _PackageCard({required this.pkg});
  final PendingPackage pkg;
  @override
  ConsumerState<_PackageCard> createState() => _PackageCardState();
}

class _PackageCardState extends ConsumerState<_PackageCard> {
  bool _busy = false;

  Future<void> _decide(bool publish) async {
    final p = widget.pkg;
    if (!await adminConfirm(context,
        title: publish ? 'Publish "${p.title}"?' : 'Send "${p.title}" back?',
        body: publish
            ? 'It goes live and travellers can book it. The operator is told.'
            : 'It goes back to draft so the operator can change it and send it again. They are told.',
        action: publish ? 'Publish' : 'Send back')) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(adminRepositoryProvider).decidePackage(p, publish: publish);
      if (!mounted) return;
      adminSnack(context, publish ? '"${p.title}" is live.' : '"${p.title}" sent back to the operator.');
      refreshAdmin(ref);
    } catch (e) {
      if (mounted) adminSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pkg;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p.coverUrl != null)
            SizedBox(
              height: 130,
              child: Image.network(p.coverUrl!, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(color: AppColors.mist)),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                AdminDetail(Icons.business_outlined, 'By ${p.operatorName ?? 'an operator'}'),
                if (p.durationDays != null) AdminDetail(Icons.calendar_today_outlined, '${p.durationDays} days'),
                AdminDetail(Icons.sell_outlined, p.price ?? 'No price set'),
                if (p.createdAt != null) AdminDetail(Icons.schedule, 'Created ${formatDate(p.createdAt!)}'),
                AdminActions(children: [
                  OutlinedButton.icon(
                    style: adminSecondary(),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => ItineraryDetailScreen(itineraryId: p.id))),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Preview'),
                  ),
                  FilledButton(style: adminPrimary(), onPressed: _busy ? null : () => _decide(true), child: const Text('Publish')),
                  OutlinedButton(style: adminSecondary(), onPressed: _busy ? null : () => _decide(false), child: const Text('Send back')),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Applications ─────────────────────────────────────────────────────────────

class _ApplicationsList extends StatelessWidget {
  const _ApplicationsList();
  @override
  Widget build(BuildContext context) => _AsyncList<PendingApplication>(
        provider: pendingApplicationsProvider,
        emptyIcon: Icons.how_to_reg_outlined,
        emptyText: 'No operators are asking to run our itineraries.\nYou can add an operator to a trip on the website.',
        intro: 'Operators asking to run one of our itineraries. Approving lets travellers choose them for that trip.',
        itemBuilder: (a) => _ApplicationCard(app: a),
      );
}

class _ApplicationCard extends ConsumerStatefulWidget {
  const _ApplicationCard({required this.app});
  final PendingApplication app;
  @override
  ConsumerState<_ApplicationCard> createState() => _ApplicationCardState();
}

class _ApplicationCardState extends ConsumerState<_ApplicationCard> {
  bool _busy = false;

  Future<void> _decide(bool approve) async {
    final a = widget.app;
    final ok = approve
        ? await adminConfirm(context,
            title: 'Approve ${a.operatorName}?',
            body: 'Travellers will be able to choose them for "${a.itineraryTitle}". They are told.',
            action: 'Approve')
        : await adminConfirm(context,
            title: 'Decline ${a.operatorName}?',
            body: 'They won\'t be able to run "${a.itineraryTitle}". They are told.',
            action: 'Decline');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ref.read(adminRepositoryProvider).decideApplication(a, approve: approve);
      if (!mounted) return;
      adminSnack(context, approve ? '${a.operatorName} can now run "${a.itineraryTitle}".' : 'Application declined.');
      refreshAdmin(ref);
    } catch (e) {
      if (mounted) adminSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.app;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(a.operatorName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            AdminDetail(Icons.map_outlined, 'Wants to run "${a.itineraryTitle}"'),
            if (a.appliedAt != null) AdminDetail(Icons.schedule, 'Asked ${formatDate(a.appliedAt!)}'),
            AdminActions(children: [
              FilledButton(style: adminPrimary(), onPressed: _busy ? null : () => _decide(true), child: const Text('Approve')),
              OutlinedButton(style: adminSecondary(), onPressed: _busy ? null : () => _decide(false), child: const Text('Decline')),
            ]),
          ],
        ),
      ),
    );
  }
}
