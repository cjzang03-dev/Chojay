import 'package:chojay/core/theme/app_theme.dart';
import 'package:chojay/features/bookings/data/bookings_providers.dart';
import 'package:chojay/features/bookings/domain/booking_request.dart';
import 'package:chojay/features/bookings/presentation/bookings_screen.dart';
import 'package:chojay/features/currency/data/exchange_rate_repository.dart';
import 'package:chojay/features/currency/presentation/exchange_rate_card.dart';
import 'package:chojay/features/favorites/data/favorites_providers.dart';
import 'package:chojay/features/itineraries/data/itineraries_providers.dart';
import 'package:chojay/features/itineraries/domain/itinerary.dart';
import 'package:chojay/features/itineraries/presentation/itinerary_detail_screen.dart';
import 'package:chojay/features/operators/data/operators_providers.dart';
import 'package:chojay/features/operators/domain/operator_profile.dart';
import 'package:chojay/features/operators/presentation/operator_profile_screen.dart';
import 'package:chojay/features/travel_info/presentation/before_you_go_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

// Renders the reworked screens at a real phone size with realistic (long)
// data. Any RenderFlex overflow or layout exception fails the test, which is
// how the full-screen price bar bug would have been caught.

const _longPrice = r'$300 – 700 per person (Nu. 2,000 – 5,000 for Indian/Regional tourists)';

final _itinerary = Itinerary(
  id: 'it-1',
  title: 'Achi Lhamo Mask Dance',
  description: 'Watch the masked dancers of Bhutan\'s oldest folk opera.\n\n⚙ Difficulty: Easy',
  durationDays: 6,
  indicativePrice: _longPrice,
  includesFlight: true,
  category: 'cultural',
  status: 'published',
  source: 'admin',
);

final _package = Itinerary(
  id: 'pk-1',
  title: 'Haa Valley Homestay Escape with a very long title that wraps',
  durationDays: 5,
  indicativePrice: r'$850 per person',
  status: 'published',
  source: 'operator_proposed',
  createdBy: 'op-1',
);

class _FakeFavorites extends FavoriteIdsNotifier {
  @override
  Future<Set<String>> build() async => {};
}

class _FakeSavedOperators extends SavedOperatorIdsNotifier {
  @override
  Future<Set<String>> build() async => {};
}

class _FakeCurrency extends SelectedCurrencyNotifier {
  @override
  Future<String> build() async => 'USD';
}

Future<void> _pump(WidgetTester tester, Widget child, List<Override> overrides) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(theme: AppTheme.light, home: child),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('itinerary page: price bar stays a slim strip and the page shows', (tester) async {
    await _pump(
      tester,
      const ItineraryDetailScreen(itineraryId: 'it-1'),
      [
        itineraryDetailProvider('it-1').overrideWith((ref) async => ItineraryDetail(
              itinerary: _itinerary,
              days: const [],
              approvedOperators: const [
                ApprovedOperator(profileId: 'op-1', fullName: 'Druk Heritage Tours', userType: 'operator'),
              ],
            )),
        favoriteIdsProvider.overrideWith(_FakeFavorites.new),
      ],
    );

    final button = find.text('Book this trip');
    expect(button, findsOneWidget);
    final bar = find.ancestor(of: button, matching: find.byType(SafeArea)).first;
    expect(tester.getSize(bar).height, lessThan(140), reason: 'price bar must not take over the screen');
    expect(find.text('Achi Lhamo Mask Dance'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Achi Lhamo Mask Dance')).dy, lessThan(844 - 140));
    expect(find.textContaining('flights extra'), findsNothing, reason: 'this trip includes flights');
  });

  testWidgets('operator page lays out with long content', (tester) async {
    await _pump(
      tester,
      const OperatorProfileScreen(operatorId: 'op-1'),
      [
        operatorDetailProvider('op-1').overrideWith((ref) async => OperatorDetail(
              summary: const OperatorSummary(
                id: 'op-1',
                name: 'Druk Heritage Tours and Treks of the Eastern Himalaya',
                location: 'Thimphu',
                packageCount: 1,
                itineraryCount: 1,
                feedbackCount: 4,
              ),
              bio: 'Family-run since 2009. ' * 6,
              website: 'drukheritage.bt',
              packages: [_package],
              itineraries: [_itinerary],
              feedback: [
                for (var i = 0; i < 4; i++)
                  OperatorFeedback(
                    comment: 'Our guide knew every monk at the dzong. Unforgettable. ' * 2,
                    createdAt: DateTime(2026, 10, 3),
                    travellerFirstName: 'Sarah',
                    itineraryTitle: 'Haa Valley Homestay Escape',
                  ),
              ],
            )),
        savedOperatorIdsProvider.overrideWith(_FakeSavedOperators.new),
      ],
    );
    expect(find.text('Their Packages'), findsOneWidget);
    expect(find.text('Chat with this operator'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Read all 4 reviews'), 300);
    expect(find.text('Read all 4 reviews'), findsOneWidget);
  });

  testWidgets('my trips: upcoming and past tabs lay out', (tester) async {
    final now = DateTime.now();
    BookingRequest booking(String id, String status, int daysAhead) => BookingRequest(
          id: id,
          itineraryId: 'it-1',
          operatorId: 'op-1',
          travelStartDate: now.add(Duration(days: daysAhead)),
          travelerCount: 2,
          status: status,
          createdAt: now,
          itineraryTitle: 'Achi Lhamo Mask Dance and the Festivals of Paro Valley',
          operatorName: 'Druk Heritage Tours',
        );
    await _pump(
      tester,
      const BookingsScreen(),
      [
        myBookingsProvider.overrideWith((ref) async => [
              booking('b1', 'confirmed', 40),
              booking('b2', 'requested', 90),
              booking('b3', 'confirmed', -10),
            ]),
        myBookingReviewsProvider.overrideWith((ref) async => {}),
      ],
    );
    expect(find.text('Waiting for operator'), findsOneWidget);
    expect(find.text('Cancel request'), findsOneWidget);
    await tester.tap(find.text('Past'));
    await tester.pumpAndSettle();
    expect(find.text('Share feedback'), findsOneWidget);
  });

  testWidgets('before you go renders', (tester) async {
    await _pump(tester, const BeforeYouGoScreen(), const []);
    expect(find.text('Sustainable Development Fee (SDF)'), findsOneWidget);
  });

  testWidgets('exchange rate card shows one currency and one rate', (tester) async {
    await _pump(
      tester,
      const Scaffold(body: SingleChildScrollView(child: ExchangeRateCard())),
      [
        selectedCurrencyProvider.overrideWith(_FakeCurrency.new),
        exchangeRateProvider.overrideWith((ref) async => ExchangeRate(
              currency: 'USD',
              ngultrumPerUnit: 88.6,
              updatedAt: DateTime(2026, 12, 1),
            )),
      ],
    );
    expect(find.text('Nu. 88.60'), findsOneWidget);
    expect(find.text('1 US Dollar ='), findsOneWidget);
  });
}
