import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../chat/presentation/chat_list_screen.dart';
import '../../help/presentation/app_tour.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import '../data/admin_repository.dart';
import 'admin_approvals_screen.dart';
import 'admin_home_screen.dart';
import 'admin_requests_screen.dart';

/// The admin's own layout in the app: what needs a decision, trip requests,
/// chat and profile. Bigger jobs (writing itineraries, festivals) stay on the
/// website, linked from Home.
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});
  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  int _index = 0;
  final _navKey = GlobalKey(debugLabel: 'admin-nav');

  static const _approvalsTab = 1, _requestsTab = 2, _chatTab = 3;

  List<TourStep> _tourSteps() {
    const n = 5;
    var i = 0;
    TourStep tab(String title, String body) {
      final slot = i++;
      return TourStep(target: () => AppTour.navItemRect(_navKey, slot, n), title: title, body: body);
    }
    return [
      tab('Home', 'What needs you today. Tap a number to go straight to it. Feedback and contact messages are here too.'),
      tab('Approvals', 'Check ID documents, publish packages and answer operator applications.'),
      tab('Requests', 'Travellers asking for a trip. Message them, or decline.'),
      tab('Chat', 'Your messages with travellers, operators and guides.'),
      tab('Profile', 'Your account, the full admin dashboard on the website, and sign out.'),
      TourStep(target: () => AppTour.rectOf(AppTour.bellKey), title: 'Notifications',
          body: 'New sign-ups, feedback and requests arrive here.'),
    ];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppTour.showOnce(context, _tourSteps());
    });
  }

  void _openApprovals(int section) {
    ref.read(adminApprovalsTabProvider.notifier).state = section;
    setState(() => _index = _approvalsTab);
  }

  @override
  Widget build(BuildContext context) {
    final approvals = (ref.watch(pendingPeopleProvider).valueOrNull?.length ?? 0) +
        (ref.watch(pendingPackagesProvider).valueOrNull?.length ?? 0) +
        (ref.watch(pendingApplicationsProvider).valueOrNull?.length ?? 0);
    final requests = ref.watch(openRequestsProvider).valueOrNull?.length ?? 0;

    ref.listen(notificationDestinationProvider, (_, dest) {
      if (dest == null) return;
      setState(() => _index = dest == 'chat' ? _chatTab : 0);
      ref.read(notificationDestinationProvider.notifier).state = null;
    });
    ref.listen(appTourRequestProvider, (_, __) {
      setState(() => _index = 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppTour.show(context, _tourSteps());
      });
    });

    Widget badged(IconData icon, int n) =>
        n > 0 ? Badge(label: Text(n > 99 ? '99+' : '$n'), child: Icon(icon)) : Icon(icon);

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          AdminHomeScreen(onOpenApprovals: _openApprovals, onOpenRequests: () => setState(() => _index = _requestsTab)),
          const AdminApprovalsScreen(),
          const AdminRequestsScreen(),
          const ChatListScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        key: _navKey,
        selectedIndex: _index,
        onDestinationSelected: (i) {
          // Coming back to a list: show what's new since last time.
          if (i != _index && i <= _requestsTab) refreshAdmin(ref);
          setState(() => _index = i);
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home'),
          NavigationDestination(
            icon: badged(Icons.fact_check_outlined, approvals),
            selectedIcon: badged(Icons.fact_check, approvals),
            label: 'Approvals',
          ),
          NavigationDestination(
            icon: badged(Icons.map_outlined, requests),
            selectedIcon: badged(Icons.map, requests),
            label: 'Requests',
          ),
          const NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chat'),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
