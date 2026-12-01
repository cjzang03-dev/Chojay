import 'package:chojay/features/travel_info/presentation/how_booking_works_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the short link opens How booking works', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: HowBookingWorksLink())));
    expect(find.textContaining('You pay only after the operator confirms.'), findsOneWidget);

    await tester.tap(find.byType(HowBookingWorksLink));
    await tester.pumpAndSettle();

    expect(find.text('How booking works'), findsOneWidget);
    expect(find.text('What "verified" means'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('If plans change'), 300);
    expect(find.text('Read the Refund Policy'), findsOneWidget);
  });
}
