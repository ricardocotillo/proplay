# Per-event Open Graph previews Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A shared `https://proplayapp.com/events/<id>` link to a public event shows that event's title, date/place/price and photo in Facebook, WhatsApp and other crawlers.

**Architecture:** A Hosting rewrite sends `/events/*` to a new Cloud Function `eventPage`. It reads `publicEvents/{id}`, fetches the live `index.html`, swaps the `og:*`/`twitter:*`/`<title>`/description tags and returns it. All tag logic lives in pure functions in `functions/src/eventPreview.ts`; the HTTP handler is thin. Any failure serves the generic page.

**Tech Stack:** TypeScript, Node 22, firebase-functions v2 (`onRequest`), firebase-admin Firestore, `node:test` + `tsx`, ImageMagick (`magick`) for the one-off JPG assets.

**Spec:** `docs/superpowers/specs/2026-12-17-event-og-preview-design.md`

## Execution note
This work is independent of PR #45. Run it on a new branch from `origin/main` (for example `git worktree add .claude/worktrees/event-og-preview -b claude/event-og-preview origin/main`) and copy the spec and this plan into it first (commit them there as the first commit). Do not switch branches inside the worktree of PR #45.

## Global Constraints

- Region `southamerica-east1`, Node 22, firebase-functions v2; `setGlobalOptions` in `functions/src/index.ts` already sets region and `maxInstances: 10`.
- Read only `publicEvents/{id}`; never expose `players` or any other field.
- Every value inserted into HTML is escaped (`&`, `<`, `>`, `"`, `'`).
- Image: `bannerUrl` only if it starts with `https://`; else `https://proplayapp.com/og/<file>-<n>.jpg`, `file` = sport with accents removed (`fútbol` -> `futbol`), `n = 1 + stableHash(id) % 3`, `stableHash(s) = s.codeUnits.fold(0, (h,c) => (h*31 + c) & 0x7fffffff)` over UTF-16 code units (same as `lib/utils/sports.dart`). Unknown sport: `https://proplayapp.com/og-image.jpg`.
- Sport JPGs: 960x504, quality 85, in `web/og/`, with `web/og/CREDITS.md` (same Unsplash sources as `assets/images/sports/CREDITS.md`). `og:image:width/height` = 960 / 504 for sport JPGs, omitted for banners; the generic `og-image.jpg` keeps its existing 1200x630 tags.
- Description: `<Sáb 20 dic · 7:00 pm> · <district, else locationAddress> · <S/ 15 | S/ 12.50 | Gratis>`; omit missing parts; time zone `America/Lima`; nothing else.
- Past events (`eventEndDate` if present else `eventDate` more than 3 h in the past): serve the generic page.
- Cache headers: event preview `public, max-age=60, s-maxage=60`; generic `public, max-age=0, s-maxage=60`; errors `no-store`. Base HTML cached in memory 60 s; fetch timeout 3 s; base URL `https://proplayapp.com/index.html`, overridable by env `BASE_HTML_URL`.
- Methods: GET and HEAD equal; any other method 405. Path must match `^/events/([A-Za-z0-9_-]{1,64})/?$`; otherwise generic.
- Deploy order: functions, then hosting. Docs in English; keep `CLAUDE.md` and `AGENTS.md` in sync.

## Review Focus

- Title containing `"`, `<script>`, `&`, emoji or accents must not break out of the `content="..."` attribute or the `<title>`.
- Event with no district, no address, price 0, or no date: description still reads cleanly with no stray ` · `.
- `bannerUrl` that is `http://`, empty or garbage: falls back to the sport JPG.
- Sport not in the canonical list: generic image, no throw.
- `eventDate` as a Firestore Timestamp vs a JS Date (tests use plain objects with `toDate()`).
- Id with path traversal or odd characters (`../x`, `a b`): generic page, no Firestore read.
- Base HTML fetch failing with a warm cache: stale cache is served; with a cold cache: 502 `no-store`.

---

### Task 1: Sport OG images

**Files:**
- Create: `web/og/{futbol,baloncesto,voleibol}-{1,2,3}.jpg` (9 files), `web/og/CREDITS.md`
- Modify: none

**Interfaces:**
- Consumes: `assets/images/sports/{sport}-{n}.webp` and its `CREDITS.md`.
- Produces: files served at `https://proplayapp.com/og/<file>-<n>.jpg` (Flutter copies `web/` into `build/web`).

- [ ] **Step 1: Generate the JPGs.** For each of the 9 WebP files run `magick <in>.webp -resize 960x504^ -gravity center -extent 960x504 -quality 85 -strip web/og/<name>.jpg`.
- [ ] **Step 2: Write `web/og/CREDITS.md`**: one line saying these are derived crops of the photos in `assets/images/sports/CREDITS.md` (Unsplash License), plus a table with the 9 derived file names mapped to the same photographer and Unsplash URL as their source row.
- [ ] **Step 3: Verify**

Run: `for f in web/og/*.jpg; do magick identify -format '%f %wx%h\n' $f; done`
Expected: 9 lines, each `960x504`.

- [ ] **Step 4: Commit**

```bash
git add web/og
git commit -m "feat: sport JPGs for link previews"
```

### Task 2: Preview logic (pure functions)

**Files:**
- Create: `functions/src/eventPreview.ts`
- Test: `functions/test/eventPreview.test.ts`

**Interfaces:**
- Consumes: nothing from other tasks.
- Produces (all exported from `functions/src/eventPreview.ts`):
  - `escapeHtml(s: string): string`
  - `stableHash(s: string): number`
  - `sportOgImage(sport: string | undefined, id: string): {url: string; width?: number; height?: number}`
  - `type PublicEventDoc = {title?: string; sport?: string; eventDate?: {toDate(): Date}; eventEndDate?: {toDate(): Date}; district?: string; locationAddress?: string; costPerPlayer?: number; bannerUrl?: string}`
  - `buildEventMeta(id: string, e: PublicEventDoc, now: Date): {title: string; description: string; url: string; image: string; imageWidth?: number; imageHeight?: number} | null` (null = past event or no title)
  - `injectMeta(html: string, m: NonNullable<ReturnType<typeof buildEventMeta>>): string`

- [ ] **Step 1: Write failing tests** in `functions/test/eventPreview.test.ts` (`node:test`, `assert/strict`), one test each:
  - `escapeHtml` turns `<a href="x">&'` into `&lt;a href=&quot;x&quot;&gt;&amp;&#39;`.
  - `stableHash('abc') === 96354` (97*31*31 + 98*31 + 99); `stableHash('')===0`.
  - `sportOgImage('fútbol', 'abc')`: hash 96354 % 3 = 0 so `.../og/futbol-1.jpg`, width 960, height 504; `sportOgImage('baloncesto','abc')` ends `baloncesto-1.jpg`; `sportOgImage('cricket','abc').url` is `https://proplayapp.com/og-image.jpg` with no width/height; `undefined` sport likewise.
  - `buildEventMeta` with title `Pichanga "viernes"`, sport `fútbol`, `eventDate` 2026-12-20T00:00:00Z (= Sat 19 dic 19:00 in Lima: assert the description starts `Sáb 19 dic · 7:00 pm`), district `Miraflores`, cost `15`: description `Sáb 19 dic · 7:00 pm · Miraflores · S/ 15`; url `https://proplayapp.com/events/<id>`; title unchanged (escaping happens in `injectMeta`).
  - cost `12.5` -> `S/ 12.50`; cost `0` -> `Gratis`; no district falls back to `locationAddress`; no place and no date yields only the price with no leading or trailing ` · `.
  - `bannerUrl: 'https://x/y.jpg'` is the image with no width/height; `'http://x/y.jpg'` and `''` fall back to the sport JPG.
  - past event: `eventDate` 4 h before `now` returns `null`; 2 h before returns a value; with `eventEndDate` 1 h before `now` and `eventDate` 5 h before, returns a value.
  - missing title returns `null`.
  - `injectMeta` on a small HTML sample containing the same tags as `web/index.html` (`<title>`, `meta name="description"`, `og:title`, `og:description`, `og:url`, `og:image`, `og:image:width`, `og:image:height`, `twitter:image`) with a hostile title `</title><script>alert(1)</script>"`: output contains no `<script>`, contains the escaped title in `<title>`, `og:title` and nothing else changed (`og:type`, `og:site_name`, `twitter:card` untouched); with a banner (no width/height) the two `og:image:*` tags are removed; with a sport JPG they read 960 and 504.

- [ ] **Step 2: Run to verify failure**

Run: `cd functions && npm test`
Expected: FAIL, `../src/eventPreview` not found.

- [ ] **Step 3: Implement the functions above** in `functions/src/eventPreview.ts`. Date line via `Intl.DateTimeFormat('es-PE', {timeZone: 'America/Lima', ...})` pieces assembled to `Sáb 19 dic · 7:00 pm` (capitalized weekday abbreviation without a dot, lowercase month abbreviation without a dot, 12-hour time with `pm`/`am` lowercase); if Node's ICU output differs, assemble from `formatToParts` and map explicitly. `injectMeta` replaces each tag with a regex keyed on its `property`/`name` (so reordering attributes in `index.html` still works) and escapes every inserted value with `escapeHtml`.

- [ ] **Step 4: Run to verify pass**

Run: `cd functions && npm test && npm run build`
Expected: all tests PASS; `tsc` reports no errors.

- [ ] **Step 5: Commit**

```bash
git add functions/src/eventPreview.ts functions/test/eventPreview.test.ts
git commit -m "feat: pure logic for per-event link previews"
```

### Task 3: `eventPage` function and Hosting rewrite

**Files:**
- Create: `functions/src/eventPage.ts`
- Modify: `functions/src/index.ts` (add `export {eventPage} from './eventPage';`), `firebase.json` (rewrite before the catch-all)
- Test: `functions/test/eventPage.test.ts`

**Interfaces:**
- Consumes: `buildEventMeta`, `injectMeta`, `PublicEventDoc` from Task 2.
- Produces:
  - `export async function renderEventPage(path: string, deps: {getEvent(id: string): Promise<PublicEventDoc | undefined>; getBaseHtml(): Promise<string>; now(): Date}): Promise<{status: number; html: string; cache: string}>` in `functions/src/eventPage.ts` (all logic, no Firebase imports at module top level except in the exported `eventPage` wiring).
  - `export const eventPage = onRequest({region: 'southamerica-east1', invoker: 'public'}, handler)`.

- [ ] **Step 1: Write failing tests** in `functions/test/eventPage.test.ts` using stub `deps`:
  - valid public event: status 200, html contains the event title in `og:title`, cache `public, max-age=60, s-maxage=60`.
  - `getEvent` returns `undefined` (private/missing): 200, html equals the base html unchanged, cache `public, max-age=0, s-maxage=60`.
  - past event: same generic result.
  - bad ids `/events/../x`, `/events/a b`, `/events/` and a 65-char id: generic result and `getEvent` is never called (counter stays 0).
  - `getEvent` throws: generic 200 result.
  - `getBaseHtml` rejects: status 502, cache `no-store`, html is a short plain string.

- [ ] **Step 2: Run to verify failure**

Run: `cd functions && npm test`
Expected: FAIL, `../src/eventPage` not found.

- [ ] **Step 3: Implement `renderEventPage`** per the Global Constraints, then the `onRequest` handler: reject non-GET/HEAD with 405; `getEvent` reads `publicEvents/{id}` via `getFirestore()`; `getBaseHtml` fetches `process.env.BASE_HTML_URL ?? 'https://proplayapp.com/index.html'` with `AbortSignal.timeout(3000)`, caches the text for 60 s in a module variable, and on fetch failure returns the stale cached text if one exists, else throws; set `Content-Type: text/html; charset=utf-8` and `Cache-Control` from the result; for HEAD send headers only.
- [ ] **Step 4: Wire up**: export from `index.ts`; in `firebase.json` hosting `rewrites`, insert `{"source": "/events/*", "function": {"functionId": "eventPage", "region": "southamerica-east1"}}` before the `**` rewrite.
- [ ] **Step 5: Run to verify pass**

Run: `cd functions && npm test && npm run build && cd .. && node -e "JSON.parse(require('fs').readFileSync('firebase.json','utf8'))"`
Expected: tests PASS, no tsc errors, JSON parses.

- [ ] **Step 6: Commit**

```bash
git add functions/src/eventPage.ts functions/src/index.ts functions/test/eventPage.test.ts firebase.json
git commit -m "feat: serve per-event Open Graph tags for public events"
```

### Task 4: Docs

**Files:**
- Modify: `docs/ARCHITECTURE.md` (hosting rewrite line ~109, the functions list, the assets note), `CLAUDE.md` and `AGENTS.md` (function list sentence in the Firebase section; add "`eventPage` (HTTP, Hosting rewrite for `/events/*`) serves per-event Open Graph tags; deploy functions before hosting" and a note that `web/og/` holds the sport JPGs with a `CREDITS.md`), `README.md` only if it lists functions or the deploy order.

**Interfaces:**
- Consumes: names from Tasks 1 to 3 (`eventPage`, `web/og/`).
- Produces: none.

- [ ] **Step 1: Update the docs** as listed, keeping `CLAUDE.md` and `AGENTS.md` identical in the edited sentences.
- [ ] **Step 2: Verify**

Run: `grep -n "eventPage" docs/ARCHITECTURE.md CLAUDE.md AGENTS.md`
Expected: at least one match in each of the three files.

- [ ] **Step 3: Commit**

```bash
git add docs CLAUDE.md AGENTS.md README.md
git commit -m "docs: document per-event link previews"
```

## Manual verification after deploy (not a task)
Deploy `functions` then `hosting`; `curl -A facebookexternalhit/1.1 https://proplayapp.com/events/<id>` shows the event tags; check one event in the Facebook Sharing Debugger and WhatsApp.

## Self-review

- Spec coverage: image JPGs and credits (T1); description, image choice, escaping, past-event guard, tag replacement (T2); function, cache, methods, id pattern, failure handling, rewrite, export (T3); docs (T4). Deploy order and manual check are in the constraints and the last section.
- Types: `PublicEventDoc`, `buildEventMeta` (returns `null` or meta) and `injectMeta` are used identically in T2 and T3.
- Review Focus: hostile title (T2 test), missing parts (T2), bad banner (T2), unknown sport (T2), Timestamp vs Date (T2 tests use `toDate()` objects), bad ids (T3), fetch failure cold (T3 test) and warm-stale (T3 implementation, covered by the Review Focus line; add a stub that resolves once then rejects if the implementer exposes the cache).
