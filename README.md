# ProPlay

ProPlay is a Flutter app for organizing and discovering amateur sports sessions ("pichangas") in Peru. Players join groups, find nearby public sessions that match their sport / age / gender, pay from their **saldo** (S/), and check in with a QR ticket.

This README is the onboarding entry point. Architecture, data model, and how-to-change-the-app live in the living guide:

- **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** — keep this file up to date as the app grows.

## What the product does

- **Accounts**: email/password, Google sign-in, password reset, profile + sports preferences.
- **Groups**: create or join with a 6-character code. Owners/admins manage members and sessions.
- **Sessions**: multi-step create flow (location, date/time, details). Templates write the first `liveSession`.
- **Matchmaking**: upcoming list is filtered by sport, gender, age, group membership, and geohash distance.
- **Credits (shown to users as "saldo" in S/, 1 credit = S/ 1)**: users buy packages via **Yape** and wait for a `superUser` to approve. Joining a session debit-charges credits.
- **Tickets**: joining a session creates a ticket with a QR / shareable validation URL. Group owners, admins, and super users can mark tickets used.

UI language is Spanish. Currency is PEN.

## Stack

| Layer | Choice |
| --- | --- |
| App | Flutter (Dart SDK `^3.13.0`), current version `1.0.7+10` |
| State | BLoC (`flutter_bloc` + `equatable`) |
| Routing | `go_router` (auth + every primary screen, including events, tickets and event creation); `Navigator.push` only for the map |
| Backend | Firebase project **`proplay-eac23`** |
| Auth | Firebase Auth (email/password + Google) |
| Data | Cloud Firestore |
| Files | Firebase Storage (profile, group, receipt images) |
| Maps | Google Maps + `map_location_picker`, `geolocator`, `dart_geohash` |
| Layout | `responsive_framework` (mobile bottom bar / desktop top bar) |
| Hosting | Firebase Hosting serves `build/web` at [proplayapp.com](https://proplayapp.com) |

There is **no Cloud Functions package** in this repo. Business writes currently happen from the client (including credit debit and ticket create).

## Documentation map

Read these in this order if you are new:

1. This README — setup and product overview
2. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — layers, Firestore, flows, conventions, known pitfalls
3. Feature notes (some are design history; the architecture guide says what is actually shipped):

| Document | What it is |
| --- | --- |
| [docs/PAYMENT_SYSTEM.md](docs/PAYMENT_SYSTEM.md) | Current Yape + admin-approval credit flow |
| [docs/PAYMENT_GATEWAY_MIGRATION_PLAN.md](docs/PAYMENT_GATEWAY_MIGRATION_PLAN.md) | Planned automated gateway (not the live path) |
| [docs/MATCHMAKING.md](docs/MATCHMAKING.md) / [docs/MATCHMAKING_2.md](docs/MATCHMAKING_2.md) | Matchmaking criteria and status |
| [docs/multi_step_session_creation.md](docs/multi_step_session_creation.md) | Session create wizard |
| [docs/sessions.md](docs/sessions.md) | Early sessions design (players subcollection was **not** implemented) |
| [docs/geofirestore.md](docs/geofirestore.md) | Reference for geohash queries |
| [docs/map_picker.md](docs/map_picker.md) | Vendor notes for `map_location_picker` |
| [docs/reporte.md](docs/reporte.md) / [docs/reporte_pasarela.md](docs/reporte_pasarela.md) | Investor / payment reports (Spanish) |

Agent working notes: [AGENTS.md](AGENTS.md), [CLAUDE.md](CLAUDE.md).

## Prerequisites

- Flutter SDK that satisfies `sdk: ^3.13.0` (`flutter doctor` should be clean for the platform you target)
- A Firebase login with access to **`proplay-eac23`**
- Android Studio / Xcode only if you run native Android or iOS
- Google Maps keys are already wired for Android, iOS, and web (see architecture guide)

## Setup

```bash
git clone <repo-url>
cd proplay
flutter pub get
```

Do **not** hand-edit generated Firebase files:

- `lib/firebase_options.dart`
- `android/app/google-services.json`
- `ios/Runner/GoogleService-Info.plist`

If you need to reconfigure platforms, use the FlutterFire CLI.

## Run

```bash
# list devices
flutter devices

flutter run                     # default device
flutter run -d chrome           # web
flutter run -d <android-id>
flutter run -d <ios-id>
```

Spanish date formatting is initialized at startup (`initializeDateFormatting('es')`).

## Common commands

```bash
flutter pub get
flutter analyze
flutter test                    # pure-function/model/bloc tests
flutter build apk
flutter build ios
flutter build web
```

Web deploy (Hosting public dir is `build/web`, SPA rewrite to `index.html`):

```bash
flutter build web
npx -y firebase-tools@latest deploy --only hosting
```

App icon generation:

```bash
dart run flutter_launcher_icons
```

## Cloud Functions

`functions/` is a TypeScript (Node 22, Firebase Functions v2) package in region `southamerica-east1`:

- `joinSession` — callable; joins the caller (balance, seats, ledger, ticket in one transaction).
- `cancelParticipation` — callable; cancels the caller's spot and refunds in full when the event is 24 h or more away.
- `mirrorPublicEvent` — Firestore trigger; keeps `publicEvents/{id}` (public, no `players`) in sync with public `liveSessions`.
- `eventPage` — HTTP; behind the Hosting rewrite `/events/*`, serves `index.html` with per-event Open Graph tags (link previews). Deploy functions before hosting.

```bash
cd functions
npm install
npm run build
npm test            # unit tests
npm run test:emulator   # emulator tests (needs Java): rules, cancelParticipation, joinSession, trigger, backfill
```

## Weekly events script

Creates one week of events from a local CSV (Admin SDK; dry-run by default; never deletes).

```bash
cd functions
cp events/events.example.csv events/events.csv   # once; gitignored. Fill GROUP_ID / OWNER_UID
gcloud auth application-default login             # once
npm run events:create -- --week 2026-12-07            # dry-run: prints CREATE / UPDATE / WARN
npm run events:create -- --week 2026-12-07 --apply   # write
```

- One row = one weekly series. Edit, add or delete rows before each run; `active=no` skips a row.
- `--week` is any date in the target week (default: next week). Times are Lima (UTC-5).
- `key` is the identity (`rec_{key}_{date}`). Never rename it or it becomes a new series. Re-runs are idempotent.
- Events with players keep their price and players; seat or price changes that would break them only warn.
- To remove an event, use "Cancelar evento" in the app (it refunds every player). `publicEvents` is filled by the existing trigger.

## Deploy order

Run by hand from the repo root, **in this order**. The rules deny every client write that the Cloud Functions replaced (balances, seats, tickets, ledger), so they go **last**, once mobile users run a build that uses the functions:

```bash
npx -y firebase-tools@latest deploy --only functions                           # 1. functions
(cd functions && npx tsx scripts/backfillPublicEvents.ts)                      # 2. copy existing public events (gcloud auth application-default login first)
flutter build web && npx -y firebase-tools@latest deploy --only hosting       # 3. web app (ship mobile builds too)
(cd functions && npx tsx scripts/auditLedger.ts)                               # 4. read-only: review flagged creditHistory rows
npx -y firebase-tools@latest deploy --only storage,firestore:indexes           # 5a. Storage rules + indexes (gallery): re-fetch the live Storage rules and diff them against storage.rules first; wait for the new index to build
npx -y firebase-tools@latest deploy --only firestore:rules                     # 5b. rules (diff against the console first)
```

The group gallery needs steps 1, 5a and 5b live **before** the web build that contains it (step 3) reaches users: its photos need the Storage rules, the new `photos` index and the album trigger. `storage.rules` replaces the console's Storage rules when deployed, so re-fetch the live ones right before and merge any difference first.

**Web push (one-time):** Firebase console → Project settings → Cloud Messaging → Web Push certificates → generate a key pair, paste the public key into `AppConstants.webPushVapidKey` (`lib/utils/constants.dart`) and redeploy hosting; until then the "Avisos en el navegador" switch stays hidden. Deploying `sendReminders` creates a Cloud Scheduler job (needs the Blaze plan and the Cloud Scheduler API; the CLI offers to enable it). Local testing: `npx -y firebase-tools@latest emulators:start --only firestore,functions,auth`.

## Repo layout

```
lib/
  main.dart                 # Firebase init, providers, GoRouter, theme
  bloc/                     # Feature BLoCs (events / states / logic)
  models/                   # Firestore / payment models
  services/                 # Firebase and payment I/O only
  screens/                  # Full-page UI
  widgets/                  # Shared UI (top/bottom nav, maps helpers)
  utils/                    # Auth helpers, geohash, ticket URLs, breakpoints
docs/                       # Living architecture + feature notes
android/ ios/ web/          # Platform shells and Firebase / Maps config
```

## First-week orientation

1. Skim `lib/main.dart` — providers, auth redirect, route table.
2. Read `lib/models/user_model.dart`, `group_model.dart`, `session_model.dart`, `ticket_model.dart`, `credit_history_model.dart`.
3. Follow one vertical slice end to end, for example **join session**:
   `SessionDetailScreen` → `SessionDetailBloc` → `SessionService.joinSession` → callable `joinSession` (server transaction: credits + players + ticket).
4. Then read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the data model, roles, and current pitfalls.

## Support / conventions

- Keep business logic out of widgets. Dispatch BLoC events; put I/O in services.
- After you change architecture, data shape, routes, or a product flow, update **`docs/ARCHITECTURE.md`** in the same PR.
- Product UI copy is Spanish; developer docs in this repo are English unless the file is an existing Spanish report.
