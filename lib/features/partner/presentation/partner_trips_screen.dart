import 'package:flutter/material.dart';

import '../../help/presentation/app_tour.dart';
import '../../notifications/presentation/notification_bell.dart';
import 'my_packages_screen.dart';
import 'partner_itineraries_screen.dart';

/// The operator's trips in one tab: our itineraries they can apply to run,
/// and the packages they write themselves.
class PartnerTripsScreen extends StatelessWidget {
  const PartnerTripsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Trips'),
          actions: [KeyedSubtree(key: AppTour.bellKey, child: const NotificationBell())],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Our itineraries'),
              Tab(text: 'My packages'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            PartnerItinerariesScreen(embedded: true),
            MyPackagesScreen(embedded: true),
          ],
        ),
      ),
    );
  }
}
