# Dark theme for the maps: design

Status: approved (2026-12-23).

## Intent

The app is dark only, but the event location picker still renders white. It should look like the rest of the app.

## Cause

The app themes itself through `material_ui`. `map_location_picker` 4.0.1 imports `package:flutter/material.dart`, so its `Theme.of` never sees `AppTheme.dark` and falls back to the light default. Google Maps tiles are also light unless a style is passed.

## Goals

- Picker (search field, suggestions, bottom card, floating buttons, bottom sheets) uses `AppColors`.
- Map tiles are dark, in the picker and in `SessionMapScreen`.

## Non-goals

- No change to how a location is picked or saved.
- No custom search bar or bottom card, no fork of the package, no new dependency.
- Small hardcoded details inside the package (separator color, secondary gray text) may stay.

## Approaches

- **A (chosen):** wrap the picker in a dark Flutter `Theme` and pass a dark JSON map style. Little code.
- **B:** replace `searchBarBuilder` and `bottomCardBuilder` with our widgets. Full control, much more code to maintain.
- **Rejected:** Cloud Console Map ID. Darkens only the map, not the search field or card.

## Design

- One new file in `lib/theme/` holding the Flutter-flavored dark theme for third-party widgets and the map style JSON, both built from `AppColors`.
- `lib/widgets/location_picker.dart`: wrap `MapLocationPicker` in that theme; set `mapStyle` in `MapLocationPickerConfig`.
- `lib/screens/session_map_screen.dart`: set `style` on `GoogleMap`.

## Verification

`flutter analyze`, `flutter test`, then a visual check in the browser of the picker, its suggestions and sheets, and the session map.

## Left to the builder

Exact map style colors and which theme fields are needed.

## Update 2026-12-23: what changed during review

The sections above record the first design. These points replace them.

- **Card below the map, on every platform.** A card floating over the map covers the Google logo and terms link: web ignores map padding, and a fixed mobile inset breaks with large text. `PickerLayout` puts the package's own card under the map, hides it while the keyboard is open and caps it at half the height. The map buttons sit at the top right.
- **New dependencies.** `pointer_interceptor` stops taps on the picker's sheets from reaching the map on web. `flutter_localizations` gives the sheets Spanish labels for screen readers.
- **Sheet actions are light, not brand red,** for contrast on the dark sheet. Only the card's Confirm button keeps the brand red.
