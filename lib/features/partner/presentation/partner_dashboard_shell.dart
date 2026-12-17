import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notifications/presentation/notifications_screen.dart';

import '../../help/presentation/app_tour.dart';
import 'guide_home_screen.dart';

import '../../auth/data/auth_providers.dart';
import '../../chat/presentation/chat_list_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import 'my_packages_screen.dart';
import 'partner_bookings_screen.dart';
import 'partner_itineraries_screen.dart';

/// The signed-in guide/operator's shell — routed here instead of the
/// tourist [HomeShell] based on `profiles.user_type`. Chat and Profile are
/// reused as-is: messaging and account info aren't role-specific. Operators
/// (not guides) additionally get a "My Packages" tab to author their own
/// itineraries, matching the website's operator-only "Itinerary Proposals"
/// tab.
class PartnerDashboardShell extends ConsumerStatefulWidget {
  const PartnerDashboardShell({super.key});

  @override
  ConsumerState<PartnerDashboardShell> createState() =>
      _PartnerDashboardShellState();
}

class _PartnerDashboardShellState extends ConsumerState<PartnerDashboardShell> {
  int _index = 0;

  final _navKey = GlobalKey(debugLabel: 'partner-nav');

  List<TourStep> _tourSteps(bool isOperator) {
    final n = isOperator ? 5 : 4;
    var i = 0;
    TourStep tab(String title, String body) {
      final slot = i++;
      return TourStep(target: () => AppTour.navItemRect(_navKey, slot, n), title: title, body: body);
    }
    return [
      isOperator
          ? tab('Itineraries', 'Our itineraries you can apply to run, and the status of your applications.')
          : tab('Home', 'Your operator, your verification and the trips you\'re guiding.'),
      if (isOperator) tab('Packages', 'Create your own packages and send them to our team for review.'),
      tab('Bookings', 'Booking requests from travellers and your confirmed trips.'),
      tab('Chat', 'Message travellers. A red number means unread messages.'),
      tab('Profile', 'Your details, help, contact us and sign out.'),
      TourStep(target: () => AppTour.rectOf(AppTour.bellKey), title: 'Notifications',
          body: 'New bookings and updates from our team. Messages are in Chat.'),
    ];
  }

  @override
  void initState() {
    super.initState();
    // First time someone reaches the main screens: walk them through the icons.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isOperator = ref.read(currentProfileProvider).valueOrNull?.userType == 'operator';
      AppTour.showOnce(context, _tourSteps(isOperator));
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOperator =
        ref.watch(currentProfileProvider).valueOrNull?.userType == 'operator';

    final tabs = [
      // Guides work through their operator, so their first tab is a home
      // screen (operator, verification, trips) rather than itineraries to apply to.
      isOperator
          ? const PartnerItinerariesScreen()
          : GuideHomeScreen(onOpenBookings: () => setState(() => _index = 1)),
      if (isOperator) const MyPackagesScreen(),
      const PartnerBookingsScreen(),
      const ChatListScreen(),
      const ProfileScreen(),
    ];
    final destinations = [
      isOperator
          ? const NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore),
              label: 'Itineraries',
            )
          : const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
      if (isOperator)
        const NavigationDestination(
          icon: Icon(Icons.card_travel_outlined),
          selectedIcon: Icon(Icons.card_travel),
          label: 'Packages',
        ),
      const NavigationDestination(
        icon: Icon(Icons.calendar_month_outlined),
        selectedIcon: Icon(Icons.calendar_month),
        label: 'Bookings',
      ),
      const NavigationDestination(
        icon: Icon(Icons.chat_bubble_outline),
        selectedIcon: Icon(Icons.chat_bubble),
        label: 'Chat',
      ),
      const NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person),
        label: 'Profile',
      ),
    ];

    final index = _index >= tabs.length ? 0 : _index;
    // A tapped notification asks for the chat or the bookings tab.
    ref.listen(notificationDestinationProvider, (_, dest) {
      if (dest == null) return;
      final bookingsTab = isOperator ? 2 : 1;
      setState(() => _index = dest == 'chat' ? bookingsTab + 1 : bookingsTab);
      ref.read(notificationDestinationProvider.notifier).state = null;
    });
    // Profile → App tour: go back to the first tab and replay the tour.
    ref.listen(appTourRequestProvider, (_, __) {
      setState(() => _index = 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppTour.show(context, _tourSteps(isOperator));
      });
    });

    return Scaffold(
      body: IndexedStack(index: index, children: tabs),
      bottomNavigationBar: NavigationBar(
        key: _navKey,
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: destinations,
      ),
    );
  }
}
