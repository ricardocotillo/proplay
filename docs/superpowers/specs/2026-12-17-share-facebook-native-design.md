# Share public events to Facebook and the system share sheet (delivery 1)

## Intent and why
Public events can be shared today only by WhatsApp or copy link (`ShareEventButton`). Organizers want more reach: Facebook, and Instagram on mobile.

## Goals
- Add "Compartir en Facebook" for every platform.
- Add "Más opciones…" on mobile (Android/iOS, native app and mobile web) that opens the system share sheet, where the user can pick Instagram.
- Keep sharing limited to public events (existing guards in `public_event_screen.dart` and `session_detail_screen.dart` stay as they are).

## Non-goals
- Instagram Story/feed sharing with an event image (needs a Meta SDK, native only). Decided against.
- Per-event link previews (Open Graph). That is delivery 2, its own design.

## Anti-goals
- A second share entry point or a second widget. Extend `ShareEventButton`.
- Firebase or any I/O in the widget (only URL launching, clipboard and the share sheet).

## Constraints
- Instagram has no web share URL; the system share sheet is the only route.
- Until delivery 2, shared links show the generic ProPlay preview.
- Product copy in Spanish; colors/text from the theme.

## Approaches
1. Buttons only (chosen for this delivery).
2. Buttons plus per-event OG through a Cloud Function and Hosting rewrite (delivery 2, recommended over a separate `/s/:id` URL: no extra URL, every event link gets a preview).
3. Same OG via a separate share URL (rejected: old links stay generic, second URL to maintain).

## Design
- `lib/utils/ticket_url_builder.dart`: add `facebookShareUri(eventId)` = `https://www.facebook.com/sharer/sharer.php?u=<eventShareUrl>`.
- `pubspec.yaml`: add `share_plus`.
- `lib/widgets/share_event_button.dart`: two new `ListTile`s in the sheet. Facebook opens `facebookShareUri` with `LaunchMode.externalApplication`. "Más opciones…" is shown only when `defaultTargetPlatform` is android or iOS and shares `'$title\n${eventShareUrl(eventId)}'` through `share_plus`.
- Test: `facebookShareUri` encodes the event URL (next to the existing URL builder tests).
- Docs: update the `ShareEventButton` lines in `docs/ARCHITECTURE.md` (line 159 and the shared widgets list).

## Left to the builder
- Exact `share_plus` version and API surface for the current Flutter/Dart SDK.
- Icons for the new tiles (theme-consistent).
