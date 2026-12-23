// Renders the third-party bottom card with the picker's strings and inset.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:map_location_picker/map_location_picker.dart';
import 'package:proplay/widgets/location_picker.dart';

void main() {
  testWidgets('bottom card is Spanish and leaves the Google logo clear', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const config = MapLocationPickerConfig(
      apiKey: 'test',
      strings: kPickerStrings,
    );
    // A long address and several matches: the tallest card.
    final results = List.generate(
      16,
      (_) => GeocodingResult(placeId: 'x', types: const []),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.bottomCenter,
          child: Builder(
            builder: (context) => defaultBottomCard(
              context,
              results.first,
              'Avenida José Larco 1301, Miraflores 15074, Provincia de Lima, '
                  'Departamento de Lima, Perú',
              false,
              results,
              config,
              () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Confirmar dirección'), findsOneWidget);
    expect(find.text('16 direcciones coincidentes'), findsOneWidget);
    final card = tester.getSize(find.byType(CustomMapCard)).height;
    debugPrint('card height: $card');
    expect(card, lessThanOrEqualTo(kPickerMapBottomInset));
  });
}
