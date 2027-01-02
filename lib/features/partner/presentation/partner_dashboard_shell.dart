import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notifications/presentation/notifications_screen.dart';

import '../../help/presentation/app_tour.dart';
import 'guide_home_screen.dart';

import '../../auth/data/auth_providers.dart';
import '../../chat/presentation/chat_list_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import 'guide_calendar_screen.dart';
import 'operator_guides_screen.dart';
import 'partner_bookings_screen.dart';
import 'partner_trips_screen.dart';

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
    const n = 5;
    var i = 0;
    TourStep tab(String title, String body) {
      final slot = i++;
      return TourStep(target: () => AppTour.navItemRect(_navKey, slot, n), title: title, body: body);
    }
    return [
      if (isOperator) ...[
        tab('Packages', 'Your own packages: add new ones, edit them, or delete ones nobody has booked.'),
        tab('Bookings', 'Booking requests from travellers. Confirm or decline them and put a guide on each trip.'),
        tab('Guides', 'Your operator code, guides asking to join, and your team.'),
      ] else ...[
        tab('Home', 'Your operator, invitations from operators, and joining a team with a code.'),
        tab('Calendar', 'Your booked trip days. Tap a free day to block it when you\'re away.'),
        tab('Bookings', 'The trips your operator has put you on.'),
      ],
      tab('Chat', 'Message travellers and your team. A red number means unread messages.'),
      tab('Profile', 'Your details, your public page, help, contact us and sign out.'),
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
      // A phone notification tapped while the app was closed: replay it so
      // the listener in build() switches tab.
      final pending = ref.read(notificationDestinationProvider);
      if (pending != null) {
        final notifier = ref.read(notificationDestinationProvider.notifier);
        notifier.state = null;
        notifier.state = pending;
      }
      final isOperator = ref.read(currentProfileProvider).valueOrNull?.userType == 'operator';
      AppTour.showOnce(context, _tourSteps(isOperator));
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOperator =
        ref.watch(currentProfileProvider).valueOrNull?.userType == 'operator';

    // Operator: Packages, Bookings, Guides. Guide (works through their
    // operator): Home, Calendar, Bookings. Then Chat and Profile for both.
    final bookingsTab = isOperator ? 1 : 2;
    final tabs = [
      if (isOperator) ...[
        const PartnerTripsScreen(),
        const PartnerBookingsScreen(),
        const OperatorGuidesScreen(),
      ] else ...[
        GuideHomeScreen(onOpenBookings: () => setState(() => _index = bookingsTab)),
        const GuideCalendarScreen(),
        const PartnerBookingsScreen(),
      ],
      const ChatListScreen(),
      const ProfileScreen(),
    ];
    final destinations = [
      if (isOperator) ...const [
        NavigationDestination(
          icon: Icon(Icons.card_travel_outlined),
          selectedIcon: Icon(Icons.card_travel),
          label: 'Packages',
        ),
        NavigationDestination(
          icon: Icon(Icons.assignment_outlined),
          selectedIcon: Icon(Icons.assignment),
          label: 'Bookings',
        ),
        NavigationDestination(
          icon: Icon(Icons.groups_outlined),
          selectedIcon: Icon(Icons.groups),
          label: 'Guides',
        ),
      ] else ...const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.calendar_month_outlined),
          selectedIcon: Icon(Icons.calendar_month),
          label: 'Calendar',
        ),
        NavigationDestination(
          icon: Icon(Icons.assignment_outlined),
          selectedIcon: Icon(Icons.assignment),
          label: 'Bookings',
        ),
      ],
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
      setState(() => _index = dest == 'chat' ? 3 : bookingsTab);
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
