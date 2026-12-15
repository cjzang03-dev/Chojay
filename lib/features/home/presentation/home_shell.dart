import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../help/presentation/icon_guide_screen.dart';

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

  @override
  void initState() {
    super.initState();
    // First time someone reaches the main screens: explain the icons.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) IconGuideScreen.showOnce(context, partner: false);
    });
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
    return Scaffold(
      body: IndexedStack(index: index, children: _tabs),
      bottomNavigationBar: NavigationBar(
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
