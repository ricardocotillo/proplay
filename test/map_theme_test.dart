// Tests the Flutter theme that third-party widgets read.
// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as app;
import 'package:proplay/theme/app_colors.dart';
import 'package:proplay/theme/map_theme.dart';

void main() {
  testWidgets('third-party widgets see the dark theme', (tester) async {
    late ThemeData theme;
    late CupertinoThemeData cupertino;
    await tester.pumpWidget(
      MapDarkTheme(
        child: Builder(
          builder: (context) {
            theme = Theme.of(context);
            cupertino = CupertinoTheme.of(context);
            return const SizedBox();
          },
        ),
      ),
    );

    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.surface, AppColors.card);
    expect(theme.colorScheme.primary, AppColors.brand);
    // Brand red on the disabled Confirm button hides the loading spinner.
    expect(theme.progressIndicatorTheme.color, AppColors.text);
    expect(cupertino.brightness, Brightness.dark);
    // Sheet actions and "Cancelar": brand red is unreadable on the dark sheet.
    expect(cupertino.primaryColor, AppColors.text);
    expect(cupertino.primaryContrastingColor, Colors.white);
  });

  testWidgets('package bottom sheets open inside the app, dark', (
    tester,
  ) async {
    late BuildContext inside;
    await tester.pumpWidget(
      app.MaterialApp(
        localizationsDelegates: kThirdPartyLocalizations,
        home: MapDarkTheme(
          child: Builder(
            builder: (context) {
              inside = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    late Brightness brightness;
    showModalBottomSheet<void>(
      context: inside,
      builder: (context) {
        brightness = Theme.of(context).brightness;
        return const Text('sheet');
      },
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('sheet'), findsOneWidget);
    expect(brightness, Brightness.dark);
    // Screen readers announce the sheet's dismiss actions in Spanish.
    expect(MaterialLocalizations.of(inside).cancelButtonLabel, 'Cancelar');
    expect(
      CupertinoLocalizations.of(inside).modalBarrierDismissLabel,
      isNot('Dismiss'),
    );
  });

  test('map style is valid JSON', () {
    expect(jsonDecode(kDarkMapStyle), isA<List<dynamic>>());
  });
}
