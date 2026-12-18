# Per-event link previews (Open Graph) for public events (delivery 2)

## Intent and why
Delivery 1 added sharing to Facebook, WhatsApp and the system share sheet. Every shared `/events/:id` link still shows the generic ProPlay preview, because social crawlers do not run JS and `web/index.html` has one static set of `og:*` tags. Organizers want a shared link to show that event: title, when/where/price, and a photo.

## Goals
- A link `https://proplayapp.com/events/<id>` to a public event returns HTML whose `og:*` / `twitter:*` tags describe that event.
- Image: the event's `bannerUrl` if present, otherwise a JPG photo of its sport (variant chosen like the app does).
- Anything else (private, missing or cancelled event, bad id, any error) serves the normal generic `index.html`. The page must never break because of this feature.

## Non-goals
- Previews for `/events` (feed), groups, tickets or any other route.
- Generated images (event title drawn on a picture), per-locale tags, structured data (JSON-LD).
- Changing how the Flutter app renders `/events/:id`.

## Anti-goals
- Leaking anything not in `publicEvents` (no `players`, no private event data).
- A second source of truth for event data: read `publicEvents/{id}` only.
- A hard dependency for normal visitors: the function can fail, the event page still loads.

## Constraints
- Hosting today has one rewrite `** -> /index.html` (`firebase.json`). The new rewrite goes before it: `/events/*` -> function `eventPage`, region `southamerica-east1`. `/events` (no id) is not matched.
- Cloud Functions live in `functions/` (TypeScript, Node 22, v2, `setGlobalOptions` region southamerica-east1, maxInstances 10).
- Deploy order from `CLAUDE.md`: functions, then hosting. The rewrite points to a function that must exist first.
- Event text is user input: every value inserted into HTML must be escaped.
- Social crawlers do not render WebP reliably: the fallback images are JPG, 1200x630.
- Every photo needs source and license in a `CREDITS.md`. New JPGs live in `web/og/` with their own `CREDITS.md` (same Unsplash sources as `assets/images/sports/CREDITS.md`).
- Copy is Spanish. Time zone for the date line is `America/Lima`.

## Approaches
1. Static tags only (rejected: that is delivery 1).
2. Hosting rewrite to a Cloud Function that serves `index.html` with per-event tags (chosen). No second URL; every existing and future link gets a preview.
3. A separate share URL such as `/s/:id` that redirects humans (rejected: links already shared stay generic, a second URL to maintain).

## Design
- New `functions/src/eventPage.ts` exporting `eventPage` (`onRequest`, region southamerica-east1, public invoker).
- Flow: parse the id from `/events/<id>` (reject anything that is not a plain Firestore id); read `publicEvents/{id}` with the Admin SDK; get the base `index.html` by fetching `https://proplayapp.com/index.html` (a real static file, so the `/events/*` rewrite does not loop), cached in memory for about 5 minutes; if the event exists, replace the `og:*` / `twitter:*` / `<title>` / description tags and respond 200 `text/html`.
- Pure, unit-testable functions in `functions/src/eventPreview.ts` (like `publicEvents.ts`): `buildEventMeta(event) -> {title, description, image, url}`, `injectMeta(html, meta) -> string`, `sportOgImage(sport, id) -> string`, `escapeHtml`.
- Description: `<Sáb 20 dic · 7:00 pm> · <district or locationAddress> · S/ <costPerPlayer>`, omitting missing parts. Title: the event title. `og:url`: the canonical event URL.
- Image: `bannerUrl` if it is an `https://` URL, else `https://proplayapp.com/og/<sport-file>-<n>.jpg` with `n = 1 + stableHash(id) % 3`, using the same `stableHash` as `lib/utils/sports.dart` (`(h*31 + c) & 0x7fffffff` over UTF-16 code units) so the preview matches the in-app card photo. Unknown sport: generic `og-image.jpg`. Sport file names follow `_fileName` (accents removed: `futbol`).
- Failure handling: missing event, non-public event, bad id, or any exception returns the generic `index.html` (200). If even the base HTML cannot be fetched, respond 502 with `no-store`; the Hosting rewrite does not fall back, so keep the base HTML cached in memory (stale is fine) to make this rare.
- Cache headers: found event `public, max-age=60, s-maxage=300`; generic fallback `public, max-age=0, s-maxage=60`; errors `no-store`.
- Assets: nine JPGs `web/og/{futbol,baloncesto,voleibol}-{1,2,3}.jpg` (1200x630, cropped from the existing Unsplash sources, quality about 80) and `web/og/CREDITS.md`.
- `firebase.json`: add `{"source": "/events/*", "function": {"functionId": "eventPage", "region": "southamerica-east1"}}` before the catch-all.
- Tests: unit tests for the pure functions: escaping of `"`, `<`, `&`, emoji and accents in titles; description with missing fields; image choice for banner, non-https banner, each sport and unknown sport; `stableHash` parity with known Dart values; `injectMeta` replaces the tags and leaves the rest untouched. After deploy, a manual check with the Facebook Sharing Debugger.
- Docs: `docs/ARCHITECTURE.md` (hosting rewrite at line ~109, functions list, assets) and the function list and deploy note in `CLAUDE.md` / `AGENTS.md`, kept in sync.

## Calls I made after the builder check (change any you disagree with)
- Past events: if `eventDate` (or `eventEndDate` when present) is more than 3 hours in the past, serve the generic page instead of a preview that advertises an old date. Cancelled events are already deleted from `publicEvents` (`cancelEvent` deletes the doc), so no `status` check is needed.
- Base HTML: fetch `https://proplayapp.com/index.html` (override with an env var for previews/emulator), cached in memory 60 s, not 5 min, so a hosting deploy is picked up fast. `index.html` itself is not fingerprinted (the build hash lives in `flutter_bootstrap.js`, fetched fresh), so a short stale window is harmless.
- Cache headers: all event responses `public, max-age=60, s-maxage=60`, so edits and an event turning private reach crawlers within a minute. Generic fallback `s-maxage=60`; errors `no-store`.
- Cold starts: no `minInstances` (it costs money all month); the page still loads, only slower on the first hit after idle. Revisit if the guest event page feels slow.
- Routing: `/events/*` matches one segment; `/events/<id>/x` falls through to the SPA. GET and HEAD behave the same; any other method gets 405.
- Images: the sport JPGs are re-encoded from the existing 960 px WebP (no larger originals are bundled), cropped to 960x504 (same 1.91:1 ratio, above Facebook's 600x315 minimum), quality 85; tags declare `og:image:width/height` 960x504 for them and omit both for banners. `bannerUrl` is trusted when it is an `https://` URL (Storage download URLs carry a token and are public).
- Description copy: place is `district`, else `locationAddress`; price `S/ <n>` with 2 decimals dropped when whole (`S/ 15`), or `Gratis` when 0 (same word the app uses); date `Sáb 20 dic · 7:00 pm` in `America/Lima`. Nothing else (no seats, format or level).

## Left to the builder
- Exact id pattern; the approach for replacing tags in `index.html` (must survive tag reordering); Spanish short-date formatting in `America/Lima`.
- In-memory cache details and the base-HTML fetch timeout (suggest 3 s).
- Whether to drop `og:image:width/height` for banners of unknown size (suggest: drop for banners, keep 1200x630 for sport JPGs).
