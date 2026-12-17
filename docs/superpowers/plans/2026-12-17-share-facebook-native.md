# Share to Facebook and system share sheet Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Public events can be shared to Facebook (all platforms) and through the system share sheet (Android/iOS, so the user can pick Instagram).

**Architecture:** Extend the existing `ShareEventButton` bottom sheet with two tiles. Facebook is a URL (`sharer.php`) built by a pure function next to `whatsappShareUri`. The system share sheet uses `share_plus`, shown only on Android/iOS (native app and mobile web).

**Tech Stack:** Flutter, `url_launcher` (present), `share_plus` (new), `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-17-share-facebook-native-design.md`

## Global Constraints

- Sharing stays limited to public events; do not touch the guards in `public_event_screen.dart` (line ~45) or `session_detail_screen.dart` (line ~66).
- Extend `ShareEventButton`; no second widget or entry point.
- No Firebase or other I/O in the widget (URL launching, clipboard, share sheet only).
- Product copy in Spanish; colors and text styles from the theme, no hard-coded colors.
- Shared text is `'$title\n${eventShareUrl(eventId)}'`, same as WhatsApp.
- Per-event Open Graph previews are out of scope (delivery 2).

## Review Focus

- Title with `&`, `#`, accents or emoji: the Facebook URL must carry only the event URL, encoded once (no double encoding).
- Desktop web / non-mobile: "Más opciones…" must not appear.
- `launchUrl` returns false or throws (no Facebook app/browser blocked): the app must not crash.
- Event id with characters needing encoding: the `u` parameter keeps the full URL.
- Sheet closes before the share sheet opens (no stacked sheets).

---

### Task 1: Facebook share URL builder

**Files:**
- Modify: `lib/utils/ticket_url_builder.dart` (append after `whatsappShareUri`)
- Test: `test/event_link_test.dart`

**Interfaces:**
- Consumes: `eventShareUrl(String eventId) -> String` (same file).
- Produces: `Uri facebookShareUri(String eventId)` in `lib/utils/ticket_url_builder.dart`.

- [ ] **Step 1: Write the failing tests** in `test/event_link_test.dart`:
  - `'facebook link carries only the event url'`: `final uri = facebookShareUri('abc');` expects `uri.host == 'www.facebook.com'`, `uri.path == '/sharer/sharer.php'`, `uri.queryParameters['u'] == 'https://proplayapp.com/events/abc'`.
  - `'facebook link encodes the url once'`: `facebookShareUri('a b').toString()` contains `u=https%3A%2F%2Fproplayapp.com%2Fevents%2Fa%20b` (single encoding; `%2520` must not appear).

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/event_link_test.dart`
Expected: FAIL, `facebookShareUri` undefined.

- [ ] **Step 3: Implement `Uri facebookShareUri(String eventId)`** with `Uri.https('www.facebook.com', '/sharer/sharer.php', {'u': eventShareUrl(eventId)})`. Add a one-line doc comment like its WhatsApp sibling. If the `a b` test shows `+` instead of `%20` for the space, adjust the expectation to what `Uri` actually emits, but keep the no-double-encoding assertion.

- [ ] **Step 4: Run to verify pass**

Run: `flutter test test/event_link_test.dart`
Expected: all tests PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/utils/ticket_url_builder.dart test/event_link_test.dart
git commit -m "feat: facebook share link builder"
```

### Task 2: Facebook and "Más opciones…" tiles

**Files:**
- Modify: `pubspec.yaml` (add `share_plus` under dependencies; run `flutter pub get`)
- Modify: `lib/widgets/share_event_button.dart`
- Test: `test/share_event_button_test.dart` (create)

**Interfaces:**
- Consumes: `facebookShareUri(String eventId) -> Uri` (Task 1), `eventShareUrl`, existing `ShareEventButton(eventId:, title:)`.
- Produces: no new public API. The sheet gains tile titles `'Compartir en Facebook'` and `'Más opciones…'`.

- [ ] **Step 1: Write the failing widget tests** in `test/share_event_button_test.dart`. Pump a `MaterialApp` with `Scaffold(appBar: AppBar(actions: [ShareEventButton(eventId: 'abc', title: 'Pichanga')]))`, tap `Icons.share_outlined`, `pumpAndSettle`:
  - `'sheet lists whatsapp, facebook and copy link'`: finds `'Compartir por WhatsApp'`, `'Compartir en Facebook'`, `'Copiar enlace'`.
  - `'más opciones shows on android'`: set `debugDefaultTargetPlatformOverride = TargetPlatform.android` (reset in `tearDown`), finds `'Más opciones…'`.
  - `'más opciones shows on iOS'`: same with `TargetPlatform.iOS`.
  - `'más opciones is hidden on desktop'`: with `TargetPlatform.linux`, `findsNothing`.

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/share_event_button_test.dart`
Expected: FAIL (Facebook and Más opciones tiles missing).

- [ ] **Step 3: Add dependency**: run `flutter pub add share_plus` (picks the latest version compatible with Dart SDK `^3.13.0`).

- [ ] **Step 4: Implement the tiles in `ShareEventButton`**, keeping the existing WhatsApp and copy tiles:
  - Facebook tile: `Icons.facebook` leading, title `'Compartir en Facebook'`; on tap capture the `ScaffoldMessenger`, pop the sheet, then `launchUrl(facebookShareUri(eventId), mode: LaunchMode.externalApplication)`. Ignore a false result; wrap in try/catch so a thrown error shows `SnackBar('No se pudo abrir Facebook')`.
  - "Más opciones…" tile: only `if (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)`; leading `Icons.ios_share`; on tap pop the sheet, then `SharePlus.instance.share(ShareParams(text: '$title\n${eventShareUrl(eventId)}'))`. Adjust to the installed `share_plus` API if it differs (older versions use `Share.share`).
  - Order: WhatsApp, Facebook, Más opciones…, Copiar enlace.
  - Import `package:flutter/foundation.dart` for `defaultTargetPlatform`.

- [ ] **Step 5: Run to verify pass**

Run: `flutter test test/share_event_button_test.dart test/event_link_test.dart`
Expected: all PASS.

- [ ] **Step 6: Run the full suite and analyzer**

Run: `flutter test && flutter analyze`
Expected: tests PASS; analyzer reports only the known `include_file_not_found` from `analysis_options.yaml`.

- [ ] **Step 7: Commit**

```bash
git add pubspec.yaml pubspec.lock lib/widgets/share_event_button.dart test/share_event_button_test.dart
git commit -m "feat: share public events to Facebook and the system share sheet"
```

### Task 3: Docs

**Files:**
- Modify: `docs/ARCHITECTURE.md` (line ~159 and the shared-widgets list at line ~629)

**Interfaces:**
- Consumes: Tasks 1 and 2 names (`facebookShareUri`, `ShareEventButton`).
- Produces: none.

- [ ] **Step 1: Update line ~159** to mention `facebookShareUri` beside `eventShareUrl` / `whatsappShareUri`, and that `ShareEventButton` offers WhatsApp, Facebook, copy link, and (Android/iOS only) the system share sheet via `share_plus`, for public events only.
- [ ] **Step 2: Update the `ShareEventButton` entry at line ~629** with the same one-line note.
- [ ] **Step 3: Verify**

Run: `grep -n "facebookShareUri\|share_plus" docs/ARCHITECTURE.md`
Expected: at least two matching lines.

- [ ] **Step 4: Commit**

```bash
git add docs/ARCHITECTURE.md docs/superpowers
git commit -m "docs: document Facebook and system share"
```

## Self-review

- Spec coverage: Facebook tile (T2), system sheet mobile-only (T2), public-only guards untouched (constraint), `facebookShareUri` + test (T1), `share_plus` (T2), docs (T3), OG excluded.
- Types: `facebookShareUri(String) -> Uri` used identically in T1 and T2.
- Review Focus: encoding (T1 tests), desktop hide (T2 tests), launch failure (T2 step 4), sheet pops before share (T2 step 4). The id-with-special-chars case is covered by the `a b` test.
