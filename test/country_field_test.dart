import 'package:chojay/core/widgets/country_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<String?>> pump(WidgetTester tester) async {
    final values = <String?>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CountryField(onChanged: values.add)),
    ));
    return values;
  }

  testWidgets('typing suggests countries and picking one sets it', (tester) async {
    final values = await pump(tester);
    await tester.enterText(find.byType(TextField), 'ger');
    await tester.pumpAndSettle();
    expect(find.text('Germany'), findsOneWidget);
    expect(find.text('Algeria'), findsOneWidget); // contains "ger"
    await tester.tap(find.text('Germany'));
    await tester.pumpAndSettle();
    expect(values.last, 'Germany');
  });

  testWidgets('a fully typed country is matched to its proper spelling', (tester) async {
    final values = await pump(tester);
    await tester.enterText(find.byType(TextField), 'india');
    expect(values.last, 'India');
  });

  testWidgets('a country not in the list is still accepted', (tester) async {
    final values = await pump(tester);
    await tester.enterText(find.byType(TextField), 'Greenland');
    expect(values.last, 'Greenland');
  });

  testWidgets('an empty box means no nationality yet', (tester) async {
    final values = await pump(tester);
    await tester.enterText(find.byType(TextField), '  ');
    expect(values.last, isNull);
  });
}
