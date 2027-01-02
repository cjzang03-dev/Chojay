import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notifications/presentation/notifications_screen.dart';

import '../../help/presentation/app_tour.dart';

import '../../bookings/presentation/bookings_screen.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_list_screen.dart';
import '../../favorites/presentation/favorites_screen.dart';
import '../../itineraries/presentation/itineraries_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../bookings/data/bookings_providers.dart';

/// The signed-in tourist's main shell: Explore, Saved, My trips, Chat,
/// Profile. Chat was dropped as its own tab in an earlier pass (the
/// assumption being every conversation here starts from a booking) but
/// that made it undiscoverable as a standalone inbox — restored as a tab
/// per explicit feedback.
/// Which bottom tab is showing, so other screens can switch tabs (e.g. a
/// sent booking request opens My trips).
final homeTabProvider = StateProvider<int>((ref) => 0);

const homeTabMyTrips = 2;
const homeTabChat = 3;

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {

  final _navKey = GlobalKey(debugLabel: 'traveller-nav');

  List<TourStep> get _tourSteps => [
        TourStep(target: () => AppTour.navItemRect(_navKey, 0, 5), title: 'Explore',
            body: 'Browse trips, operators and festivals in Bhutan.'),
        TourStep(target: () => AppTour.navItemRect(_navKey, 1, 5), title: 'Saved',
            body: 'Tap the heart on any trip or operator to keep it here.'),
        TourStep(target: () => AppTour.navItemRect(_navKey, 2, 5), title: 'My trips',
            body: 'Your booking requests, confirmed trips and past trips.'),
        TourStep(target: () => AppTour.navItemRect(_navKey, 3, 5), title: 'Chat',
            body: 'Message operators and guides. A red number means unread messages.'),
        TourStep(target: () => AppTour.navItemRect(_navKey, 4, 5), title: 'Profile',
            body: 'Your details, help, contact us and sign out.'),
        TourStep(target: () => AppTour.rectOf(AppTour.bellKey), title: 'Notifications',
            body: 'Updates about your bookings. Messages are in Chat.'),
        TourStep(target: () => AppTour.rectOf(AppTour.searchKey), title: 'Search',
            body: 'Find a trip by place or name.'),
        TourStep(target: () => AppTour.rectOf(AppTour.filterKey), title: 'Filter',
            body: 'Show only trips of the length you want.'),
      ];

  @override
  void initState() {
    super.initState();
    // First time someone reaches the main screens: walk them through the icons.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openPendingDestination();
      AppTour.showOnce(context, _tourSteps);
    });
  }
  /// A phone notification tapped while the app was closed sets its
  /// destination before this screen exists; replay it now so the listener
  /// in build() switches tab.
  void _openPendingDestination() {
    final pending = ref.read(notificationDestinationProvider);
    if (pending == null) return;
    final notifier = ref.read(notificationDestinationProvider.notifier);
    notifier.state = null;
    notifier.state = pending;
  }

  static const _tabs = [
    ItinerariesScreen(),
    FavoritesScreen(),
    BookingsScreen(),
    ChatListScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadMessageCountProvider);
    final index = ref.watch(homeTabProvider);
    // A tapped notification asks for the chat or the trips tab.
    ref.listen(notificationDestinationProvider, (_, dest) {
      if (dest == null) return;
      if (dest == 'chat') {
        ref.invalidate(conversationsProvider);
        ref.read(homeTabProvider.notifier).state = homeTabChat;
      } else {
        ref.invalidate(myBookingsProvider);
        ref.read(homeTabProvider.notifier).state = homeTabMyTrips;
      }
      ref.read(notificationDestinationProvider.notifier).state = null;
    });
    // Profile → App tour: go back to Explore and replay the tour.
    ref.listen(appTourRequestProvider, (_, __) {
      ref.read(homeTabProvider.notifier).state = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppTour.show(context, _tourSteps);
      });
    });
    return Scaffold(
      body: IndexedStack(index: index, children: _tabs),
      bottomNavigationBar: NavigationBar(
        key: _navKey,
        selectedIndex: index,
        onDestinationSelected: (i) {
          // These lists stay loaded in the background (the Chat badge keeps
          // conversations alive), so reload them whenever they're opened.
          if (i == homeTabChat) ref.invalidate(conversationsProvider);
          if (i == homeTabMyTrips) ref.invalidate(myBookingsProvider);
          ref.read(homeTabProvider.notifier).state = i;
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Explore',
          ),
          const NavigationDestination(
            icon: Icon(Icons.favorite_border_rounded),
            selectedIcon: Icon(Icons.favorite_rounded),
            label: 'Saved',
          ),
          const NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'My trips',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.chat_bubble_outline),
            ),
            selectedIcon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.chat_bubble),
            ),
            label: 'Chat',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
