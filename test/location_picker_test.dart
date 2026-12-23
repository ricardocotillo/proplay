// The picker's own layout around the third-party map and bottom card.
// ignore_for_file: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:map_location_picker/map_location_picker.dart';
import 'package:proplay/theme/app_colors.dart';
import 'package:proplay/theme/map_theme.dart';
import 'package:proplay/widgets/location_picker.dart';

void main() {
  Future<void> pumpLayout(WidgetTester tester, Widget card) {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        // The Scaffold consumes the keyboard inset, as the event form does.
        home: Scaffold(
          body: MapDarkTheme(
            child: PickerLayout(
              map: const SizedBox.expand(key: Key('map')),
              card: card,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('card hides while the keyboard is open', (tester) async {
    await pumpLayout(tester, const Text('card'));
    expect(find.text('card'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();

    expect(find.text('card'), findsNothing);
  });

  testWidgets('a tall card leaves the map half of the height', (tester) async {
    await pumpLayout(tester, const SizedBox(height: 2000));

    expect(tester.getSize(find.byKey(const Key('map'))).height, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card buttons stay brand red', (tester) async {
    late Color primary;
    await pumpLayout(
      tester,
      Builder(
        builder: (context) {
          primary = CupertinoTheme.of(context).primaryColor;
          return const SizedBox();
        },
      ),
    );

    expect(primary, AppColors.brand);
  });

  testWidgets('bottom card is in Spanish', (tester) async {
    const config = MapLocationPickerConfig(
      apiKey: 'test',
      strings: kPickerStrings,
    );
    final results = List.generate(
      16,
      (_) => GeocodingResult(placeId: 'x', types: const []),
    );

    await pumpLayout(
      tester,
      Builder(
        builder: (context) => defaultBottomCard(
          context,
          results.first,
          'Avenida José Larco 1301, Miraflores',
          false,
          results,
          config,
          () {},
        ),
      ),
    );

    expect(find.text('Confirmar dirección'), findsOneWidget);
    expect(find.text('16 direcciones coincidentes'), findsOneWidget);
  });
}
