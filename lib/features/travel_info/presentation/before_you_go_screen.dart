import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Essentials for a first trip to Bhutan. Wording matches the website's
/// travel-info page; fee figures were checked against published Department
/// of Tourism figures on [_lastChecked] — update both together whenever the
/// government announces a change.
class BeforeYouGoScreen extends StatelessWidget {
  const BeforeYouGoScreen({super.key});

  static const _lastChecked = '1 Dec 2026';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Before you go')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_outlined, size: 18, color: AppColors.success),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Last checked $_lastChecked. Rules can change — your operator '
                    'confirms the exact fees for your trip before you pay anything.',
                    style: TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.himalayanGreenDark),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const _Section(
            icon: Icons.badge_outlined,
            title: 'Visa',
            body: [
              'Most nationalities need a visa before arriving. It costs US\$40 '
                  '(one-time, non-refundable) and is applied for online with '
                  'Bhutan\'s Department of Immigration — your operator usually '
                  'does this once your trip is confirmed.',
              'Citizens of India, Bangladesh and the Maldives don\'t need a visa '
                  '— they get an entry permit. Indian citizens can use a passport '
                  'or voter ID card.',
            ],
          ),
          const _Section(
            icon: Icons.payments_outlined,
            title: 'Sustainable Development Fee (SDF)',
            body: [
              'A government fee per person, per night, on top of your package '
                  'price. It funds free healthcare, education and conservation.',
            ],
            fees: [
              ('International adult', 'US\$100 / night'),
              ('Children 6–11', 'US\$50 / night'),
              ('Children under 6', 'Free'),
              ('Indian citizens', 'Nu. 1,200 / night'),
            ],
            footer: 'Bangladesh & Maldives citizens: ask your operator for your '
                'rate. Each trip\'s Included tab says whether SDF is in the price.',
          ),
          const _Section(
            icon: Icons.wb_sunny_outlined,
            title: 'Best time to visit',
            body: [
              'Spring (March–May) and autumn (September–November) are peak '
                  'season, with clear mountain views and most major festivals. '
                  'Summer brings monsoon rain; winter is cold, dry and clear.',
            ],
          ),
          const _Section(
            icon: Icons.terrain_outlined,
            title: 'Altitude & fitness',
            body: [
              'Main towns sit at 1,300–2,800 m with light walking. The Tiger\'s '
                  'Nest hike takes several hours uphill, and multi-day treks can '
                  'climb above 3,500 m. Tell your operator about any health '
                  'concerns.',
            ],
          ),
          const _Section(
            icon: Icons.flight_land_outlined,
            title: 'Getting there',
            body: [
              'Most travellers fly into Paro, Bhutan\'s only international '
                  'airport, on Drukair or Bhutan Airlines via Delhi, Kathmandu, '
                  'Bangkok, Kolkata, Dhaka or Singapore. Overland entry from India '
                  'is usually through Phuentsholing.',
            ],
          ),
          const _Section(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Money',
            body: [
              'The currency is the Ngultrum (Nu.), equal in value to the Indian '
                  'rupee. ATMs and card payments are common in main towns; carry '
                  'cash for villages. See today\'s rate on your Profile tab.',
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.body,
    this.fees = const [],
    this.footer,
  });

  final IconData icon;
  final String title;
  final List<String> body;
  final List<(String, String)> fees;
  final String? footer;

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
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.mist,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: AppColors.himalayanGreen),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  for (final paragraph in body)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(paragraph,
                          style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.stoneGrey)),
                    ),
                  if (fees.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    for (final (label, amount) in fees)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: Color(0x14000000))),
                        ),
                        child: Row(
                          children: [
                            Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
                            Text(amount, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                  ],
                  if (footer != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(footer!,
                          style: const TextStyle(fontSize: 12.5, height: 1.5, color: AppColors.stoneGrey)),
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
