# Map Dark Theme Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The location picker and session map render dark, like the rest of the app.

**Architecture:** `map_location_picker` reads Flutter's `material.dart` theme, not the app's `material_ui` one, so a second, small Flutter `Theme` wraps the picker. The map tiles get a JSON style.

**Tech Stack:** Flutter, `map_location_picker` 4.0.1, `google_maps_flutter` 2.19.

**Spec:** [docs/superpowers/specs/2026-12-23-map-dark-theme-design.md](../specs/2026-12-23-map-dark-theme-design.md)

## Global Constraints

- Colors come from `AppColors` (`lib/theme/app_colors.dart`).
- No new dependency, no fork of the package, no custom search bar or bottom card.
- No change to how a location is picked or saved.

## Review Focus

- Bottom sheets (map type, nearby places) open from the picker: dark, not white.
- Typed text and suggestion rows in the search field: readable on the dark surface.
- Confirm button while the address loads (disabled): visible, not white.
- Google logo and terms link: still visible on the dark map.

No widget test reaches these: the map is a platform view. Step 6 checks them by eye.

---

### Task 1: Dark picker and dark maps

**Files:**
- Create: `lib/theme/map_theme.dart`
- Modify: `lib/widgets/location_picker.dart` (`build`), `lib/screens/session_map_screen.dart` (`GoogleMap`)
- Test: `test/map_theme_test.dart`

**Interfaces:**
- Produces: `const String kDarkMapStyle` (Google Maps style JSON array) and `class MapDarkTheme extends StatelessWidget { const MapDarkTheme({super.key, required Widget child}); }`

- [ ] **Step 1: Write the failing test**

```dart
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
```

- [ ] **Step 2: Run it, expect failure**

Run: `flutter test test/map_theme_test.dart`
Expected: FAIL, `map_theme.dart` does not exist.

- [ ] **Step 3: Implement `lib/theme/map_theme.dart`**

Import `package:flutter/material.dart` (on purpose, comment why), not `material_ui`. `MapDarkTheme` returns a `Theme` with `ColorScheme.dark` mapped like `AppTheme.dark` (surface `card`, onSurface `text`, onSurfaceVariant `muted`, outlineVariant `border`, primary `brand`, onPrimary white), `scaffoldBackgroundColor: AppColors.page`, and `cupertinoOverrideTheme` (brightness dark, primary `brand`, contrasting white).

`kDarkMapStyle`: geometry `#1A1D23`, label fill `#8A909B`, label stroke `#0F1115`, roads `#262A31`, highways `#353A44`, water `#0F1115`, parks `#17211C`.

- [ ] **Step 4: Apply it**

`location_picker.dart`: wrap the returned `MapLocationPicker` in `MapDarkTheme`; add `mapStyle: kDarkMapStyle` to `MapLocationPickerConfig`.
`session_map_screen.dart`: add `style: kDarkMapStyle` to `GoogleMap`.

- [ ] **Step 5: Verify**

Run: `flutter test && flutter analyze`
Expected: tests pass; analyze shows nothing new (`include_file_not_found` already exists).

- [ ] **Step 6: Visual check**

Run the web app, open create event, check picker, suggestions, both bottom sheets, and a session's map. Every Review Focus line holds.

- [ ] **Step 7: Commit**

```bash
git add lib/theme/map_theme.dart lib/widgets/location_picker.dart lib/screens/session_map_screen.dart test/map_theme_test.dart
git commit -m "feat: dark theme for location picker and session map"
```

> Review changes after this plan ran are recorded at the end of the [design](../specs/2026-12-23-map-dark-theme-design.md).
