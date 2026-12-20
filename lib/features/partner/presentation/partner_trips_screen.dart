import 'package:flutter/material.dart';

import '../../help/presentation/app_tour.dart';
import '../../notifications/presentation/notification_bell.dart';
import 'my_packages_screen.dart';

/// The operator's Packages tab: only the packages they write themselves.
/// Our curated itineraries are applied for from their public trip page.
class PartnerTripsScreen extends StatelessWidget {
  const PartnerTripsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My packages'),
        actions: [KeyedSubtree(key: AppTour.bellKey, child: const NotificationBell())],
      ),
      body: const MyPackagesScreen(embedded: true),
    );
  }
}
