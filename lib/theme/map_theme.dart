// Flutter's own material library on purpose: map_location_picker reads this
// `Theme`, not the `material_ui` one that AppTheme.dark builds.
// ignore_for_file: deprecated_member_use
import 'package:flutter/cupertino.dart'
    show CupertinoLocalizations, CupertinoThemeData;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:proplay/theme/app_colors.dart';

/// Third-party sheets use Flutter's material, which `material_ui`'s app does
/// not localize; without these they throw when opened.
const List<LocalizationsDelegate<dynamic>> kThirdPartyLocalizations = [
  _Spanish<MaterialLocalizations>(GlobalMaterialLocalizations.delegate),
  _Spanish<CupertinoLocalizations>(GlobalCupertinoLocalizations.delegate),
];

/// Loads Spanish whatever the app locale is: setting the app locale would leave
/// `material_ui`, which only ships English, without its own strings.
class _Spanish<T> extends LocalizationsDelegate<T> {
  final LocalizationsDelegate<T> delegate;

  const _Spanish(this.delegate);

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) => delegate.load(const Locale('es'));

  @override
  bool shouldReload(_Spanish<T> old) => false;
}

/// The dark theme for third-party map widgets.
class MapDarkTheme extends StatelessWidget {
  final Widget child;

  const MapDarkTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.brand,
          onPrimary: Colors.white,
          surface: AppColors.card,
          onSurface: AppColors.text,
          onSurfaceVariant: AppColors.muted,
          outlineVariant: AppColors.border,
        ),
        scaffoldBackgroundColor: AppColors.page,
        // Brand red hides the spinner on the disabled Confirm button.
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: AppColors.text,
        ),
        cupertinoOverrideTheme: const CupertinoThemeData(
          brightness: Brightness.dark,
          // Sheet actions: brand red is unreadable on the dark sheet. The
          // card's Confirm button restores it (see PickerLayout).
          primaryColor: AppColors.text,
          primaryContrastingColor: Colors.white,
        ),
      ),
      child: child,
    );
  }
}

/// Google Maps JSON style matching the app's dark palette.
const String kDarkMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#1A1D23"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#8A909B"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#0F1115"}]},
  {"featureType": "poi.park", "elementType": "geometry", "stylers": [{"color": "#17211C"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#262A31"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#353A44"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0F1115"}]}
]
''';
