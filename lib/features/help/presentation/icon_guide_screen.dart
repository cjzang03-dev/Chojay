import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';

/// A plain-language key to every icon in the app: what it means and what
/// tapping it does. Shown once after the first sign-in and always reachable
/// from Profile → Icon guide.
class IconGuideScreen extends StatelessWidget {
  const IconGuideScreen({super.key, required this.partner, this.firstRun = false});

  /// Guides and operators see their own tabs instead of the traveller tabs.
  final bool partner;

  /// First time it opens: shows a "Got it" button at the bottom.
  final bool firstRun;

  static const _seenKey = 'icon_guide_seen_v1';

  /// Opens the guide once per install, the first time someone reaches the
  /// main screens.
  static Future<void> showOnce(BuildContext context, {required bool partner}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_seenKey) ?? false) return;
    await prefs.setBool(_seenKey, true);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => IconGuideScreen(partner: partner, firstRun: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = partner ? _partnerSections : _travellerSections;
    return Scaffold(
      appBar: AppBar(title: const Text('Icon guide')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.xl),
        children: [
          const Text(
            'What each icon means and what happens when you tap it. '
            'You can open this guide again any time from Profile.',
            style: TextStyle(color: AppColors.stoneGrey, height: 1.5),
          ),
          for (final section in sections) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              section.title.toUpperCase(),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: AppColors.stoneGrey,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < section.items.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 64),
                    _GuideRow(item: section.items[i]),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: firstRun
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Got it'),
                ),
              ),
            )
          : null,
    );
  }
}

class _GuideItem {
  const _GuideItem(this.icon, this.name, this.meaning);
  final IconData icon;
  final String name;
  final String meaning;
}

class _GuideSection {
  const _GuideSection(this.title, this.items);
  final String title;
  final List<_GuideItem> items;
}

class _GuideRow extends StatelessWidget {
  const _GuideRow({required this.item});
  final _GuideItem item;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${item.name}. ${item.meaning}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.himalayanGreen.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, size: 20, color: AppColors.himalayanGreen),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    item.meaning,
                    style: const TextStyle(color: AppColors.stoneGrey, fontSize: 13, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Shared across both guides.
const _topBar = _GuideSection('Top of the screen', [
  _GuideItem(Icons.notifications_none_rounded, 'Notifications',
      'Updates about your bookings, messages and account. A red number shows how many are new.'),
  _GuideItem(Icons.search_rounded, 'Search', 'Type a trip or operator name to find it.'),
  _GuideItem(Icons.tune_rounded, 'Filters', 'Narrow the list by trip type. Turns red while a filter is on.'),
]);

const _chat = _GuideSection('Chat', [
  _GuideItem(Icons.send_rounded, 'Send', 'Sends your message.'),
  _GuideItem(Icons.done_all, 'Read', 'Shown under your message once the other person has read it.'),
  _GuideItem(Icons.hiking_rounded, 'Guide', 'This conversation is with a licensed guide.'),
  _GuideItem(Icons.business_center_rounded, 'Operator', 'This conversation is with a tour operator.'),
]);

const _profile = _GuideSection('Profile', _profileItems);

const _travellerSections = [
  _GuideSection('Bottom menu', [
    _GuideItem(Icons.explore_outlined, 'Explore', 'Browse trips, operators and festivals.'),
    _GuideItem(Icons.favorite_border_rounded, 'Saved', 'Trips and operators you saved with the heart.'),
    _GuideItem(Icons.calendar_month_outlined, 'My trips',
        'Your booking requests, confirmed trips and past trips.'),
    _GuideItem(Icons.chat_bubble_outline, 'Chat',
        'Your conversations with operators and guides. A red number shows unread messages.'),
    _GuideItem(Icons.person_outline, 'Profile', 'Your details, help, settings and sign out.'),
  ]),
  _topBar,
  _GuideSection('On a trip', [
    _GuideItem(Icons.favorite_border_rounded, 'Save',
        'Tap the heart to save a trip or operator. A filled heart means it is saved; tap again to remove it.'),
    _GuideItem(Icons.schedule_rounded, 'Length', 'How many days and nights the trip lasts.'),
    _GuideItem(Icons.landscape_rounded, 'Difficulty', 'How demanding the trip is: easy, moderate or challenging.'),
    _GuideItem(Icons.verified_outlined, 'Verified operator',
        'Our team has checked this operator\'s business details.'),
    _GuideItem(Icons.check_circle_rounded, 'Included', 'Part of the trip price.'),
    _GuideItem(Icons.cancel_rounded, 'Not included', 'Paid separately, for example the SDF fee or flights.'),
    _GuideItem(Icons.add, 'More / fewer people',
        'Use plus and minus on the booking form to set how many people are travelling.'),
    _GuideItem(Icons.chevron_right_rounded, 'Open', 'Opens the full details.'),
  ]),
  _GuideSection('My trips', [
    _GuideItem(Icons.hourglass_top_rounded, 'Waiting', 'Your request has been sent and is waiting for a reply.'),
    _GuideItem(Icons.history_rounded, 'Past trips', 'Trips you have finished. You can leave a review here.'),
    _GuideItem(Icons.festival_rounded, 'Festival', 'A festival happening in Bhutan.'),
  ]),
  _chat,
  _GuideSection('Profile', [
    _GuideItem(Icons.assignment_outlined, 'Before you go', 'Visa, SDF fee, seasons and money in Bhutan.'),
    ..._profileItems,
  ]),
];

const _partnerSections = [
  _GuideSection('Bottom menu', [
    _GuideItem(Icons.explore_outlined, 'Itineraries', 'The trips you can be assigned to or have proposed.'),
    _GuideItem(Icons.card_travel_outlined, 'My Packages',
        'Operators only: create and edit your own packages and send them for review.'),
    _GuideItem(Icons.calendar_month_outlined, 'Bookings', 'Booking requests from travellers and confirmed trips.'),
    _GuideItem(Icons.chat_bubble_outline, 'Chat',
        'Your conversations with travellers. A red number shows unread messages.'),
    _GuideItem(Icons.person_outline, 'Profile', 'Your details, help, settings and sign out.'),
  ]),
  _topBar,
  _GuideSection('Packages', [
    _GuideItem(Icons.add_rounded, 'New', 'Start a new package, or add a day to one.'),
    _GuideItem(Icons.edit_rounded, 'Edit', 'Change a package or a day.'),
    _GuideItem(Icons.delete_outline_rounded, 'Delete', 'Removes it. You will be asked to confirm first.'),
  ]),
  _GuideSection('Your status', [
    _GuideItem(Icons.hourglass_top_rounded, 'Pending', 'Your application is waiting for our team to review it.'),
    _GuideItem(Icons.check_circle_outline, 'Approved', 'Approved by our team and visible to travellers.'),
    _GuideItem(Icons.cancel_outlined, 'Not approved', 'Not approved yet. Check the reason, update and try again.'),
  ]),
  _GuideSection('Bookings', [
    _GuideItem(Icons.calendar_month_outlined, 'Travel date', 'The day the trip starts.'),
    _GuideItem(Icons.group_outlined, 'Group size', 'How many people are travelling.'),
    _GuideItem(Icons.chat_bubble_outline, 'Message', 'Opens a chat with the traveller who made the booking.'),
  ]),
  _chat,
  _profile,
];

// The Profile items both guides share (traveller guide adds "Before you go").
const _profileItems = [
  _GuideItem(Icons.edit_rounded, 'Edit', 'Change your name, photo or details.'),
  _GuideItem(Icons.handshake_outlined, 'How booking works', 'Requests, payment and refunds, step by step.'),
  _GuideItem(Icons.support_agent_rounded, 'Contact us', 'Message our team on WhatsApp or by email.'),
  _GuideItem(Icons.rate_review_outlined, 'Send feedback', 'Tell us what to fix or improve.'),
  _GuideItem(Icons.shield_outlined, 'Privacy & account', 'Your data, the privacy policy, and deleting your account.'),
  _GuideItem(Icons.help_outline_rounded, 'Icon guide', 'Opens this page.'),
  _GuideItem(Icons.logout_rounded, 'Sign out', 'Signs you out of the app on this phone.'),
];
