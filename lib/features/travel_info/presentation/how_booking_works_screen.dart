import 'package:flutter/material.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';

/// The full explanation of booking, payment and refunds, kept in one place
/// instead of repeated on every trip and operator page. Wording matches the
/// website's /how-booking-works page; update both together.
class HowBookingWorksScreen extends StatelessWidget {
  const HowBookingWorksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('How booking works')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Journey in Bhutan connects you with Bhutanese tour operators. '
              'Here\'s what happens from finding a trip to the day you travel.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.stoneGrey,
              ),
            ),
          ),
          const _Step(
            number: 1,
            title: 'Find a trip',
            body: [
              'Our itineraries are planned by our team, and list the verified '
                  'operators who can run them. You choose one.',
              'Operator packages are trips an operator designed themselves.',
              'Prices are sample prices per person. Government fees (SDF, visa) '
                  'and flights may be extra — each trip says which.',
            ],
          ),
          const _Step(
            number: 2,
            title: 'What "verified" means',
            body: [
              'Before an operator can list a package or accept a booking, our team '
                  'checks that the information they gave us is true: who they are '
                  'and their business details.',
              'It isn\'t a guarantee of trip quality, so read other travellers\' '
                  'feedback and ask the operator anything in chat.',
            ],
          ),
          const _Step(
            number: 3,
            title: 'Send a booking request — free',
            body: [
              'Pick your dates and group size. A request costs nothing and doesn\'t '
                  'commit you. You can cancel it from My trips until the operator '
                  'confirms.',
            ],
          ),
          const _Step(
            number: 4,
            title: 'The operator confirms',
            body: [
              'Before you pay anything, agree these in chat so there\'s a record: '
                  'your exact dates, the total price and what it includes, the '
                  'deposit and when the rest is due, and their cancellation terms '
                  'if they differ from ours.',
            ],
          ),
          const _Step(
            number: 5,
            title: 'Pay',
            body: [
              'You only pay after the operator confirms. Most trips are paid to the '
                  'operator directly (bank transfer, Wise or PayPal); custom trips '
                  'planned by our team are paid to Journey in Bhutan, and say so.',
              'Only pay using the details shown with your booking. After paying, '
                  'upload a screenshot — the person you paid confirms it.',
            ],
          ),
          _Step(
            number: 6,
            title: 'If plans change',
            body: const [
              'Our standard terms apply unless the operator gave you different '
                  'terms in writing before you paid: a full refund if you cancel 30 '
                  'days or more before arrival, less after that, and a full refund '
                  'if we or the operator cancel.',
            ],
            action: (
              'Read the Refund Policy',
              () => openExternal(context, SiteLinks.refund),
            ),
          ),
          const _Step(
            number: 7,
            title: 'After your trip',
            body: [
              'Once your trip has started, you can leave written feedback about the '
                  'operator in My trips. Only travellers with a confirmed booking can.',
            ],
          ),
          _Step(
            number: 8,
            title: 'If something goes wrong',
            body: const [
              'Talk to your operator in chat first. If you can\'t sort it out, '
                  'contact us with your booking details and we\'ll help both sides '
                  'reach a fair outcome.',
            ],
            action: (
              'Email us',
              () => openExternal(context, 'mailto:${SiteLinks.supportEmail}'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.body,
    this.action,
  });

  final int number;
  final String title;
  final List<String> body;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.mist,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$number',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.himalayanGreen,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final paragraph in body)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        paragraph,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: AppColors.stoneGrey,
                        ),
                      ),
                    ),
                  if (action != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: action!.$2,
                        child: Text(action!.$1),
                      ),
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

/// One short line for booking and chat buttons, linking to the full
/// explanation instead of repeating it.
class HowBookingWorksLink extends StatelessWidget {
  const HowBookingWorksLink({super.key, this.center = false});

  final bool center;

  @override
  Widget build(BuildContext context) {
    // Its own node, so screen readers announce and activate it as a link
    // instead of folding it into the surrounding header.
    return Semantics(
      container: true,
      link: true,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const HowBookingWorksScreen()),
        ),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text.rich(
            const TextSpan(
              text: 'You pay only after the operator confirms. ',
              children: [
                TextSpan(
                  text: 'How booking works ›',
                  style: TextStyle(
                    color: AppColors.himalayanGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: const TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppColors.stoneGrey,
            ),
          ),
        ),
      ),
    );
  }
}
