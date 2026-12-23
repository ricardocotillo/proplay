// Tests the Flutter theme that third-party widgets read.
// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
    expect(cupertino.brightness, Brightness.dark);
    expect(cupertino.primaryColor, AppColors.brand);
    expect(cupertino.primaryContrastingColor, Colors.white);
  });

  test('map style is valid JSON', () {
    expect(jsonDecode(kDarkMapStyle), isA<List<dynamic>>());
  });
}
