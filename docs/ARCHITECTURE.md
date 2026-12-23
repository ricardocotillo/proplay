# ProPlay Architecture & Maintainability Guide

Living document. Update this file in the same PR whenever you change architecture, Firestore shape, routes, providers, or a user-facing flow.

Last reviewed against the codebase: 2026-11-26. App version in `pubspec.yaml`: **1.0.7+10**.

---

## 1. Product snapshot

ProPlay connects athletes in Peru with group and public sports sessions.

| Concept | Meaning |
| --- | --- |
| **Group** | A club/community around one sport. Join via a 6-character code. |
| **Session template** | The "recipe" written when someone creates an event. |
| **Live session** | The joinable instance shown on Home / Sessions / group pages. |
| **Saldo** (credits) | In-app balance stored on the user; 1 credit = S/ 1. Users only ever see "saldo" in S/ (formerly "pro coins"). Packages are sold by Yape with a fee ("incluye comisión"). Support WhatsApp for organizer verification: `AppConstants.supportWhatsApp`. |
| **Ticket** | Proof of join. QR + `https://proplayapp.com/validate-ticket?id=...&token=...`. |
| **Super user** | Admin flag on the user document. Can approve Yape purchases and validate any ticket. |

Supported sports (canonical `value` strings — keep them identical everywhere):

`fútbol`, `baloncesto`, `voleibol`

Single source: `kSports` in `lib/utils/sports.dart`. Every screen iterates it; never keep a local list.

---

## 2. High-level architecture

```
┌─────────────────────────────────────────────────────────┐
│  Screens / Widgets                                      │
│  dispatch events, listen to states, never call Firebase │
└──────────────────────────┬──────────────────────────────┘
                           │ events / states
┌──────────────────────────▼──────────────────────────────┐
│  BLoCs                                                   │
│  orchestrate use cases, map service results to UI state │
└──────────────────────────┬──────────────────────────────┘
                           │ injected services
┌──────────────────────────▼──────────────────────────────┐
│  Services                                                │
│  Firebase Auth / Firestore / Storage / payment adapters │
└──────────────────────────┬──────────────────────────────┘
                           │
┌──────────────────────────▼──────────────────────────────┐
│  Firebase (proplay-eac23)                                │
│  Auth · Firestore · Storage · Hosting                    │
└─────────────────────────────────────────────────────────┘
```

Rules of the road:

1. **Never put business logic in widgets.** Dispatch a BLoC event.
2. **Services do I/O only.** They do not emit UI states.
3. **BLoCs receive services via constructor injection.**
4. **UI talks to BLoCs and to `context.currentUser`**, not to Firebase (except two admin/history screens — see §10).

Known exception: `CreditHistoryScreen` queries Firestore directly. New work should not copy this pattern; put it in a service + BLoC.

---

## 3. Application bootstrap

`lib/main.dart` is the composition root.

### Startup

1. `WidgetsFlutterBinding.ensureInitialized()`
2. `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`
3. `initializeDateFormatting('es')`
4. `runApp(MyApp())`

### Global providers

**Repositories (services)**

| Provider | Implementation |
| --- | --- |
| `AuthService` | Firebase Auth |
| `UserService` | `users` collection |
| `GroupService` | `groups` + members (depends on `UserService`) |
| `CreditHistoryService` | `creditHistory` + user balance writes |
| `PaymentService` | `StubPaymentService` (always succeeds) |
| `YapeService` | reads first doc in `yape` |

**App-wide BLoCs**

| BLoC | Responsibility |
| --- | --- |
| `AuthBloc` | login / register / Google / logout / password reset / refresh user |
| `UserBloc` | profile, match info, profile image URL |
| `GroupBloc` | create / join / list / delete groups |
| `CreditBloc` | instant stub purchase + pending Yape purchase |

Feature BLoCs (`SessionBloc`, `SessionDetailBloc`, `CreateSessionBloc`, `GroupDetailBloc`, `GroupEditBloc`, `MyTicketsBloc`, `ValidateTicketBloc`) are created closer to the screen that needs them.

`GroupBloc` currently constructs a **new** `GroupService` instead of reading the provided one. Prefer `context.read<GroupService>()` if you touch that provider.

### Auth-gated router

`GoRouter` is created once, after the first non-`AuthInitial` state. `GoRouterRefreshStream` listens to `AuthBloc` so redirects re-run on login/logout.

Redirect rules:

- Unauthenticated users may only visit `/welcome`, `/login` and `/registration`. A guest on `/` goes to `/welcome`; a guest on any other gated deep link (e.g. the ticket QR `/validate-ticket?id=&token=`) goes to `/login?from=<that link>` and returns to it after signing in.
- URLs are real paths (`usePathUrlStrategy()` in `main`), not `/#/...`: the ticket QR and shared event links (`https://proplayapp.com/events/<id>`) depend on it. Hosting rewrites `/events/*` to the `eventPage` function (per-event Open Graph tags for link previews, see Cloud Functions) and `**` to `index.html`.
- Authenticated users hitting those three routes go to `?from=` when it is a safe in-app path (`safeFrom` in `lib/utils/auth_redirect.dart`), else `/`. Build auth links with `authPath('/login' | '/registration', from: ...)`: the guest event CTA and the desktop top bar (on `/events/:id`) do, so a guest returns to the event after signing up or in.
- Custom scheme `proplay://success|pending|failure` remaps to `/payment/...` (Mercado Pago return path; not the live Yape flow).

While `AuthBloc` is still `AuthInitial`, a spinner `MaterialApp` is shown (no router yet).

---

## 4. Routing

### GoRouter table

| Path | Name | Screen |
| --- | --- | --- |
| `/` | `home` | `HomeScreen` |
| `/sessions` | `sessions` | `EventsFeedScreen` (same feed as `/events`) |
| `/events` | `events` | `EventsFeedScreen` — public feed, **open to guests** |
| `/events/:id` | `event-detail` | `EventScreen` — the one event page: `SessionDetailScreen` (players, join, cancel, organizer tools) when signed in, `PublicEventScreen` (read-only `publicEvents`) for guests; **open to guests** |
| `/tickets/:id` | `ticket-detail` | `TicketDetailScreen` (ticket id `{sessionId}_{userId}`) |
| `/group/:id/create-event` | `create-event` | `CreateSessionScreen` (superUsers who are owner/admin of the group; others see "Publicar eventos está disponible…" with a back button; `canCreateEvent` in `lib/utils/manage_event.dart`) |
| `/groups` | `groups` | `GroupsScreen` — the user's groups, create and join by code |
| `/profile` | `profile` | `ProfileScreen` — saldo, edit profile, saldo history, approve saldo (superUser), log out |
| `/create-event` | `create-event-open` | `CreateSessionScreen(groupId: '')`: an open event (no group, always public, `creatorId == uid`). superUser only (`canCreateOpenEvent` in `lib/utils/manage_event.dart`, `canCreateOpenEvent()` in `firestore.rules`; `adminRedirect` guards the route). Entry: `CreateEventButton` (desktop top bar; extended floating button on Explorar and Mis partidos on mobile) and `OrganizerCtaCard` (Explorar; closing it lasts the app session) |
| `/create-group` | `create-group` | `CreateGroupScreen` |
| `/edit-profile` | `edit-profile` | `EditProfileScreen` |
| `/purchase-credits` | `purchase-credits` | `PurchaseCreditsScreen` |
| `/credit-history` | `credit-history` | `CreditHistoryScreen` |
| `/credit-approval` | `credit-approval` | `CreditApprovalScreen` — super user only (`adminRedirect` sends others to `/`) |
| `/payment/success` | `payment-success` | `PaymentSuccessScreen` |
| `/payment/pending` | `payment-pending` | `PaymentPendingScreen` |
| `/payment/failure` | `payment-failure` | `PaymentFailureScreen` |
| `/tickets` | `tickets` | `MyTicketsScreen` ("Mis partidos") |
| `/validate-ticket` | `validate-ticket` | `ValidateTicketScreen` (`?id=&token=`) |
| `/group/:id` | `group-detail` | `GroupDetailScreenLoader` |
| `/group/:id/edit` | `group-edit` | `GroupEditScreenLoader` |
| `/group/:id/info` | `group-info` | `GroupInfoScreenLoader` |
| `/welcome` | `welcome` | `LandingScreen` (public landing page) |
| `/login` | `login` | `LoginScreen` |
| `/registration` | `registration` | `RegistrationScreen` |

`/` (with its children) and `/events*` live inside a `ShellRoute` (`AppShell`, `lib/widgets/app_shell.dart`). `/welcome`, `/login` and `/registration` stay outside it. Active nav item logic: `lib/utils/shell_nav.dart`.

Loaders exist so a deep link with only an id can stream the document, then hand a fully built model to the real screen.

### Still using `Navigator.push`

Only `SessionMapScreen` (a one-off map view). Event, ticket and create-event pages are routes: link with `eventPath` / `ticketPath` / `createEventPath` (`lib/utils/app_paths.dart`). A page that returns a result (cancel event, create event) uses `context.push<bool>` and `context.pop(true)`, with `context.go` as the fallback when it was opened from a link.

When you add a new primary destination, register it in `GoRouter` and navigate with `context.go` / `context.push`. Keep `Navigator.push` only for true one-off sheets if you must.

Ticket validation URL builder: `lib/utils/ticket_url_builder.dart` → `https://proplayapp.com/validate-ticket?id=<ticketId>&token=<uuid>`. The scanner reads the ticket by id (the rules let organizers `get` it) and checks the token; a token-only query is allowed only for a superUser (rules are not filters), so old token-only QRs work only for a superUser. Same file: `eventShareUrl` / `whatsappShareUri` / `facebookShareUri` for `ShareEventButton` (public events only; private ones have no guest page): WhatsApp, Facebook, copy link and, on Android/iOS only, the system share sheet via `share_plus`.

---

## 5. Directory map

```
lib/
├── main.dart
├── firebase_options.dart          # generated — do not edit
├── bloc/<feature>/                # *_bloc.dart, *_event.dart, *_state.dart
├── models/
├── services/
├── screens/
├── widgets/
└── utils/
```

Naming:

| Kind | File |
| --- | --- |
| Screen | `{name}_screen.dart` |
| Route loader | `{name}_screen_loader.dart` |
| Widget | `{name}.dart` |
| Model | `{name}_model.dart` |
| Service | `{name}_service.dart` |
| BLoC | `{name}_bloc.dart` / `_event.dart` / `_state.dart` |

Import order: Flutter → packages → `package:proplay/...`.

Most BLoCs keep event/state in sibling files. `SessionBloc`, `CreateSessionBloc`, and `GroupEditBloc` use `part` / `part of` instead. Either style is fine; do not mix both inside one feature.

---

## 6. State management conventions

```dart
// Correct
context.read<AuthBloc>().add(AuthLoginRequested(email: e, password: p));

// Wrong
await AuthService().signInWithEmailAndPassword(email, password);
```

- `BlocBuilder` — rebuild UI from state.
- `BlocListener` — one-shot side effects (snackbars, navigation).
- `BlocConsumer` — both.
- States and events extend `Equatable`. Prefer `const` constructors.

### Current user

```dart
final user = context.currentUser;   // read once
final user = context.watchUser;     // rebuilds on AuthBloc change
bool ok = context.isAuthenticated;
```

Defined in `lib/utils/auth_helper.dart`. After a write that changes the user document (credits, profile), dispatch `AuthRefreshUserRequested` so `AuthAuthenticated.userModel` stays fresh.

### Responsive shell

`responsive_framework` breakpoints in `main.dart` (Tailwind-ish): mobile `<640`, SM, tablet, desktop `>=1024`, XL, 2XL, 4K.

- Mobile and tablet: `AppBottomNav` for signed-in users on the top level of a destination (`showsBottomNav`); no drawer. Destinations: Explorar, Mis partidos, Grupos, Perfil (`lib/utils/shell_nav.dart`).
- Desktop (above tablet): `AppShell` renders `AppTopBar` (brand, the four destinations, wallet, avatar menu; guests get Ingresar / Crear cuenta) above every page of the `ShellRoute`; pages keep their own app bar, flattened by the shell.
- Sport photos: `assets/images/sports/{sport}-{1..3}.webp` (sources in `CREDITS.md` there); `sportPhoto(sport, seed)` in `lib/utils/sports.dart` picks a stable variant per event id for events without a banner. Link previews use 9 JPGs (960x504) in `web/og/` (sources in `web/og/CREDITS.md`); `eventPage` picks the variant with the same `stableHash`, so it matches the in-app card.
- Helpers: `ResponsiveLayout`, `ResponsiveConstrainedBox` in `lib/widgets/responsive_layout.dart`.

Theme: primary `#BA1B1D`, light surfaces. Set in `MaterialApp.router`.

---

## 7. Firestore data model

Firebase project: **`proplay-eac23`**. Firestore rules are checked in as `firestore.rules` (`firebase.json` points to it); deploy them **before** hosting with `npx -y firebase-tools@latest deploy --only firestore:rules`. There is no index file: production indexes live in the Firebase console.

```
users/{uid}
  └─ groups/{groupId}            # { role, joinedAt }

groups/{groupId}
  └─ members/{userId}            # { role, joinedAt }

sessionTemplates/{templateId}
liveSessions/{sessionId}         # players[] embedded on the document
  ├─ waitlist/{uid}              # server-written: { status waiting|offered, joinedAt, offerExpiresAt?, name }; a user reads only their own
  └─ lateCancels/{uid}           # server-only: { spendId, createdAt, refunded } for cancels inside 24 h
tickets/{sessionId}_{userId}
documents/{type}_{number}        # uniqueness lock: { uid, createdAt }
users/{uid}/fcmTokens/{token}     # web push device: { createdAt, platform, token }
users/{uid}/noShows/{eventId}    # server-written: { eventId, title, at }; the user reads their own
notificationsSent/{kind}_{id}    # server-only: claims a notification so it is sent once
creditHistory/{id}
yape/{id}                        # first doc wins — admin QR / phone / name
```

### `users/{uid}` — `UserModel`

| Field | Type | Notes |
| --- | --- | --- |
| `uid` | string | Same as Auth uid and document id |
| `email` | string | |
| `firstName`, `lastName` | string | |
| `profileImageUrl` | string? | Storage download URL |
| `gender` | string? | Used by matchmaking |
| `age` | int? | Used by matchmaking |
| `profileCompletionDismissed` | bool | Home can skip the match-info prompt |
| `createdAt` | timestamp | |
| `credits` | **string** | Always 2 decimals, e.g. `"15.00"` |
| `superUser` | bool | Admin |
| `blockedUntil` | timestamp? | Joining is paused until then (3 no-shows in 90 days). Written only by Cloud Functions; clients cannot change it |
| `sports` | string[] | Canonical sport values |
| `documentType` | string | `dni` \| `ce` (`DocumentType.name`). Mandatory at registration; `''` on legacy docs, which add one once in the join flow (`UserService.claimDocument`); `joinSession` / `joinWaitlist` refuse accounts without one |
| `documentNumber` | string | Normalized (trim + uppercase). DNI: 8 digits. CE: 9–12 alphanumerics |
| `documentChangedAt` | timestamp | Last document correction. Absent until the first one (registration and the legacy first claim do not set it, so the first correction is free); the next is allowed 30 days later. Written only by `changeDocument`; clients cannot write it (rules) |

`isMatchInfoComplete` is `gender != null && age != null`.

Membership is **not** an array on the user document. It is `users/{uid}/groups/{groupId}`.

`GroupService.streamUserGroups` queries `groups.where('members' arrayContains userId)`. Create/join writes the **members subcollection**, not a `members` array on the group. Treat `streamUserGroups` as stale; list groups via `getUserGroups`.

### `groups/{groupId}` — `GroupModel`

| Field | Type |
| --- | --- |
| `id`, `name`, `code`, `sport` | string (`code` is 6-char A–Z / 0–9) |
| `createdBy` | uid of owner |
| `createdAt` | timestamp |
| `members` | string[]? — **often unused** |
| `profileImageUrl` | string? |

Roles in `groups/{id}/members/{uid}.role`: `owner` | `admin` | `label: administrador / miembro / propietario`.

Rules on roles (they authorize organizer actions in rules and Cloud Functions): a user may create only their own member doc, as `member` (join by code) or as `owner` when `groups/{id}.createdBy` is them (create group). `createdBy` is set to the creator and never changes. Only the group owner changes roles or removes members; anyone may leave. Only a superUser can change `users/{uid}.superUser`.

Join/create also writes the reciprocal `users/{uid}/groups/{groupId}` doc. Role changes must update **both** sides (`GroupService.updateMemberRole` already does).

### `groups/{groupId}/photos/{photoId}` — gallery photo

| Field | Type |
| --- | --- |
| `url` | string, the Storage download URL of this photo's own file (the rule requires `https://firebasestorage.googleapis.com/v0/b/{bucket}/o/group_gallery%2F{groupId}%2F{photoId}.jpg…`, so a member cannot point a photo at an outside image) |
| `storagePath` | string, always `group_gallery/{groupId}/{photoId}.jpg` (the doc id is the file name) |
| `uploadedBy` | uid of the member who uploaded it |
| `eventId` | string or **null**; the key is always present. `null` = loose photo; else an event of this group that already started (the rule checks both) |
| `createdAt` | server timestamp |

Members of the group read; a member creates only their own; nothing updates a photo; the uploader deletes theirs (even after leaving the group) and owner/admin delete any. The file lives in Storage under `group_gallery/{groupId}/` (`storage.rules`: members read, images under 5 MB, the uploader or owner/admin delete). Clients delete the file first, then the document.

### `groups/{groupId}/albums/{albumId}` — gallery album summary

| Field | Type |
| --- | --- |
| `eventId` | string or null (null for the loose album) |
| `title` | string, copied from the event on every sync (a renamed event renames its album); if the event is gone the album keeps its last title (`"Evento"` if it never had one); `"Sin evento"` for the loose album |
| `eventDate` | timestamp or null, copied the same way |
| `photoCount` | number |
| `coverPhotoId`, `coverUrl` | the cover photo and its URL |
| `updatedAt` | server timestamp |

`albumId` is the event id, or the fixed id `loose` for photos with no event. **Server-written only**: the `onGalleryPhotoWritten` trigger recomputes the album with a `count()` after each photo write (it creates the album, and deletes it when the last photo goes); `setAlbumCover` (callable, owner/admin) changes the cover. Members read; clients never write it. A cover chosen by an organizer is kept until that photo is deleted, then the newest photo takes over. `syncAlbum` reads and writes inside one transaction, so two syncs of the same album are serialized and the last one sees every photo.

### `sessionTemplates/{id}` — `SessionTemplateModel`

Written by `SessionService.createSessionTemplate`, which also inserts the first `liveSessions` doc. Fields: `groupId`, `creatorId`, `title`, `eventDate`, `eventEndDate`, `durationInMinutes` (computed), `maxPlayers`, `totalCost`, `costPerPlayer` (`totalCost / maxPlayers`), `isPrivate`, `sport`, `minAge`, `maxAge`, `desiredGender`, location + GeoFirestore `g` / `l`, optional `district`, `format`, `bannerUrl`. `groupId: ''` marks an **open event** (no group, `isPrivate` always `false`, `creatorId` required); the same marker is on `liveSessions` and `publicEvents`. Only `canCreateOpenEvent` (Dart and rules) decides who may create one; group helpers in the rules return false for an empty `groupId`.

Weekly repeat is built into the create flow (see *Recurring events*); the `rrule` of `docs/sessions.md` is not implemented. Ops script `functions/scripts/createRecurringEvents.ts` creates weekly events from a local CSV with deterministic ids: template `rec_{key}`, live session `rec_{key}_{YYYY-MM-DD}` (see README).

### `liveSessions/{id}` — `SessionModel`

Same scheduling / matchmaking / location fields, plus:

| Field | Type | Notes |
| --- | --- | --- |
| `templateId` | string | Parent template |
| `status` | string | First session is `'OPEN'` |
| `playerCount` | int | Denormalized length of `players` |
| `minPlayers` | int? | Optional minimum (whole number ≥ 2, ≤ `maxPlayers`). Below it 24 h before the start the server cancels the event and refunds everyone (see *Minimum players*). Also on the template and the public projection |
| `players` | `SessionUserModel[]` | Embedded, not a subcollection |
| `g` | string | Geohash |
| `l` | `[lat, lng]` | GeoFirestore pair |
| `district` | string? | From the map picker (`locality` → `sublocality` → `administrative_area_level_3`); absent on old events |
| `format` | string? | Optional free text (e.g. "7 vs 7"); absent on old events |
| `bannerUrl` | string? | Optional banner image download URL (Storage `event_banners/{groupId}/{ts}.jpg`, or `event_banners/open/{creatorId}/{ts}.jpg` for an open event). Set on `sessionTemplates` at creation and copied to the first live session; absent on old events |

`SessionUserModel`: `uid`, `firstName`, `lastName`, `profileImageUrl`, `joinedAt`, `receiptUrl?`, `isConfirmed`.

List queries deliberately drop `players` to keep payloads small. Detail views stream the full document.

Players are embedded on the document. The waitlist is a subcollection (`waitlist/{uid}`), see *Waitlist* below.

### `tickets/{sessionId}_{userId}` — `TicketModel`

Created **inside** the join transaction. Status: `valid` | `used`. A cancelled ticket is **deleted** by `cancelParticipation`. Includes a denormalized snapshot of event + user so the ticket screen works if the live session later changes.

Extra fields: `pricePaid` (number, written by the client at join; optional on legacy tickets), which the rule caps at the session's `costPerPlayer` and which the server caps again at refund time. Only the holder of a still-`valid` ticket can re-issue it (rule); a used ticket cannot be revived. Rejoining after a cancel is a plain create. Keeping `cancelled` tickets for history is a planned follow-up (own plan).

Snapshot also holds `userDocumentType` / `userDocumentNumber`, so `ValidateTicketScreen` shows `DNI 12345678` to door staff without reading `users/`.

Lookups: by `userId` (client-sorted by `eventDate`), or by `validationToken`.

### `documents/{type}_{number}`

Uniqueness lock, e.g. `dni_12345678`. Fields: `uid`, `createdAt`. Written in the same transaction as `users/{uid}` by `UserService.createUserWithDocument`, or, for a legacy account that has no document yet, by `UserService.claimDocument` (rules `documentFirstClaim`: stored type empty, valid format, lock for the same uid in the same write, owner only; any later change is server-only); a second claim throws `DocumentAlreadyRegistered`. A correction goes through the `changeDocument` callable (`UserService.changeDocument`, Profile → "Documento de identidad"): one transaction checks the 30-day cooldown (`users.documentChangedAt`), claims the new lock, releases the old one and updates the profile; tickets already issued keep their old document snapshot. Rules (`firestore.rules`): `get` for signed-in users; `create` only in the same write as the owner's `users/{uid}` doc that declares exactly that document (`getAfter`), with `uid == auth.uid`; no update/delete/list. `users/{uid}` cannot change `documentType`/`documentNumber` after creation, and a ticket's document snapshot must equal the holder's profile.

### `publicEvents/{sessionId}` — projection

Written **only** by the `mirrorPublicEvent` Cloud Function (rules: `read: true`, `write: false`). One document per `liveSessions` doc with `isPrivate == false`; deleted when the event becomes private or is deleted. Copies scheduling, price, seats (`playerCount`/`maxPlayers`), sport, age/gender, location (incl. `g`/`l`), `district`, `format`, `bannerUrl`, plus `groupName` (organizer). It **never** contains `players`. The public feed and `/events/:id` read this collection only. Existing events are copied once by `functions/scripts/backfillPublicEvents.ts`.

### `creditHistory/{id}` — `CreditHistoryModel`

Ledger. Amounts are doubles. User **balance** remains a 2-decimal string.

| `status` | When |
| --- | --- |
| `pending` | Yape request waiting for super user |
| `completed` | Balance already applied |
| `approved` / `rejected` | Admin decision on a purchase |
| `failed` / `refunded` | Reserved |

| `entryType` | `direction` | Typical source |
| --- | --- | --- |
| `purchase` | `credit` | `payment` |
| `spend` | `debit` | `session` (join) |
| `refund` | `credit` | player cancel (`cancelParticipation`), organizer cancel (`cancelEvent`) or removal (`removePlayer`); doc id `refund_{spendId}`, so each spend refunds once |
| `adjustment` | either | `admin` |

Player cancel goes through `cancelParticipation` (refund 24 h or more before). Organizer cancel (`cancelEvent`) and removal (`removePlayer`) always refund in full. A reviewed purchase also stores `reviewedBy` / `reviewedAt`.

### `yape`

First document: `{ name, phone, qr }`. Shown on the purchase screen.

---

## 8. Core flows

### Authentication

```
LoginScreen / RegistrationScreen
  → AuthLoginRequested | AuthRegisterRequested | AuthGoogleSignInRequested
  → AuthService (Firebase Auth)
  → UserService.createUserWithDocument (claims documents/{key}) / getUser
  → optional GroupService.joinGroup(code)
  → AuthAuthenticated
  → GoRouter redirect to /
```

- Google (web): `signInWithPopup`. Native: `signInWithProvider`.
- DNI or carnet de extranjería is mandatory (email and Google). Registration screen validates it before the Google popup opens.
- If claiming the document fails (duplicate, network), the just-created Auth user is deleted (`AuthService.deleteCurrentUser`) — no orphan accounts.
- Google from the login screen with an unknown account: Auth user deleted, error "Primero regístrate…". No account exists without a document.
- New Google users split `displayName` into first/last and copy `photoURL`.
- Invalid invite code still creates the account: `AuthSuccessWithInfo` (snackbar) then `AuthAuthenticated` (the router only treats the latter as signed in). Auth error copy is Spanish (`AuthService._handleAuthException`).
- Password reset: `AuthPasswordResetRequested` → email → `AuthPasswordResetEmailSent` → back to unauthenticated.
- `AuthBloc` listens to `authStateChanges`. If Auth exists but the Firestore user is not written yet (Google race), it **does not** flip to unauthenticated.

### Groups

```
CreateGroupScreen → GroupCreateRequested → GroupService.createGroup
  writes groups/{id}, members/{creator}=owner, users/{uid}/groups/{id}=owner

Join (home / registration) → GroupJoinRequested → join by code
  role = member; rejects if already a member

Group detail loader streams groups/{id}
GroupDetailBloc loads members by fetching each user doc
  owner/admin can toggle admin ↔ member or remove
```

`SessionDetailBloc` and `ValidateTicketBloc` both decide who manages an event with `canManageEvent` (`lib/utils/manage_event.dart`), the same rule as the server (`functions/src/adminPolicy.ts`): the event `creatorId`, a group owner/admin (member role) or a superUser. Keep the two in sync.

### Sessions

Create (pushed from the group sessions screen), 3 steps: location → date/time → details (`docs/multi_step_session_creation.md`).

```
CreateSessionBloc → SessionService.createSessionTemplate
  → sessionTemplates add
  → liveSessions add (status OPEN, playerCount 0)
```

Home / Sessions:

```
LoadAllUserSessions → getAllUpcomingSessions
  group sessions ∪ public sessions
  filter: sport ∈ user.sports, gender, age, optional radius
  sort: distance if GPS available, else eventDate
```

Home asks for location (`geolocator`) and offers (never forces) a sports / gender / age dialog once, when missing and not dismissed.

Join:

```
SessionDetailBloc.JoinSession
  → SessionService.joinSession → callable `joinSession` (southamerica-east1)
      one transaction, all reads before writes; uid from request.auth only:
      0. already a player with a ticket → return its id (retry-safe, no charge)
      1. reject (functions/src/joinPolicy.ts): private event (missing isPrivate = private)
         and not a group member; price or seat limit not a valid number (price < 0,
         seats <= 0); event started (server clock); full; balance (users/{uid}) < price.
         Before these (`joinSession`, and `joinWaitlist`): the account must have a DNI/CE
         (`hasIdentityDocument`); legacy accounts add it in the join dialog first.
         Deploy order for this gate: rules → hosting → functions (functions first would
         refuse legacy players before they can add a document).
         `changeDocument` (document correction) follows the usual order: functions →
         hosting → rules; the rules only freeze `documentChangedAt` against clients.
         The price is rounded to cents once and used for the debit, ledger and ticket
      2. debit users/{uid}.credits
      3. creditHistory spend, id `spend_{sessionId}_{uid}_{token}`
      4. append the player built from users/{uid} (never the payload), bump playerCount
      5. write tickets/{sessionId}_{uid} (new validationToken, pricePaid, document snapshot)
  → SessionDetailLoaded(isCurrentUserJoined) → AuthRefreshUserRequested + ticket screen
```

Gender/age are a feed filter only; the server does not enforce them. The rules deny any client write to seats, tickets, balances and ledger rows (plan PR 5), so app builds older than the callables can no longer join, cancel, approve or delete.

Organizer actions (callables in `functions/src/organizer.ts`, allowed for the group owner/admin, the event's `creatorId` or a superUser, only before the event starts; `canManageEvent` in `adminPolicy.ts`):

- **Cancelar evento** (event menu, `SessionDetailBloc` `CancelEvent` → `cancelEvent`): refunds each current player's latest unrefunded spend in full, deletes all tickets and the event (the mirror trigger drops the public copy), then the screen closes and the group list reloads.
- **Retirar** a player (`RemoveUserFromSession` → `removePlayer`): frees the seat, deletes the ticket, refunds in full. Refused when the ticket was used.
- **Presente** (roster check-in): organizers see a "Presente" chip per player and "Asistencia: X/Y presentes" on the event page. `TogglePresence` → `SessionService.checkInPlayer` → callable `checkInPlayer` sets the ticket `used` (present) or back to `valid` (absent); idempotent. Marking present opens 15 min before the start (`CHECK_IN_LEAD_MS` in `functions/src/checkInPolicy.ts`; before it the callable throws `failed-precondition`) and never closes; undo is allowed any time. A ticket validated by QR shows as present. The roster follows `SessionService.streamPresentUids` (tickets of the event, read as organizer; the query needs the group id for the rules).

Cancel (player):

```
SessionDetailBloc.CancelParticipation
  → SessionService.cancelParticipation → callable `cancelParticipation` (southamerica-east1)
      one transaction, all reads before writes; uid comes from request.auth only:
      1. reject unless the uid is in players[], the ticket (if any) is `valid`, and the event has not started
         (`eventDate` missing/invalid or in the past → `failed-precondition`)
      2. refundable = eventDate - now >= 24 h (server time)
      3. refund source = latest `spend` creditHistory row for (uid, session) without `refundedAt`;
         amount = min(spend.creditAmount, session.costPerPlayer). `ticket.pricePaid` is informational only
      4. players[] filtered, playerCount updated; ticket deleted
      5. if refundable and amount > 0: users/{uid}.credits += amount, spend row gets `refundedAt`,
         creditHistory `refund` row with id `refund_{spendId}` (one refund per spend row)
  → SessionDetailCancelled → AuthRefreshUserRequested + snackbar
```

Public feed:

```
EventsFeedBloc.EventsFeedStarted → SessionService.getPublicEvents (publicEvents, next 30 days)
  → applyFeedFilters (sport, district, day part [Lima time], max price, format;
    gender/age only for signed-in users) → sortFeed (distance if GPS, else date)
```

Guests tap a card → `/events/:id` (`PublicEventScreen`, "Ingresa para unirte" → `/login?from=/events/:id`; login's "Regístrate" link keeps `from`, so sign-in and sign-up both return to the event). Signed-in users get the full page at the same URL (`EventScreen` switches on `watchUser`, so a guest who signs in lands on it); its bottom bar shows Unirse / Evento finalizado / Evento lleno / "Te faltan S/ X" + Recargar (`joinBlock` in `lib/utils/join_availability.dart`, display only). Errors reach the UI through `userMessage` (`lib/utils/error_message.dart`). Home leads with the same `EventsFeedView`, independent of the groups load; "De tus grupos" (the next events of the user's groups, `GroupEventsRow`) sits below it; the groups list lives on the Grupos tab.

### Cloud Functions (`functions/`)

TypeScript, Node 22 (Node 20 was decommissioned on 2026-10-30), v2 API, all in `southamerica-east1` (the Firestore database location; a Firestore trigger must be in the DB region). `cancelParticipation`, `joinSession`, `joinWaitlist`, `leaveWaitlist`, `changeDocument` (and the scheduled `expireWaitlistOffers`, `autoCancelUnderfilled`, `recordAttendance`) and the organizer / credit callables, `mirrorPublicEvent` (`onDocumentWritten('liveSessions/{id}')`), the gallery's `onGalleryPhotoWritten` (`onDocumentWritten('groups/{groupId}/photos/{photoId}')`: recounts the photo's album with `count()`, creates or deletes the album doc and keeps its cover; `syncAlbum`, tested directly, is its core) and `setAlbumCover` (callable, owner/admin; the photo must belong to the album), and for web push `sendReminders` (scheduled), `notifyCreditApproved` and `claimDeviceToken` (triggers), and `eventPage` (public HTTP function behind the Hosting rewrite `/events/*`: reads `publicEvents/{id}`, fetches the live `https://proplayapp.com/index.html` (in-memory cache 60 s, stale copy if a refresh fails, 502 `no-store` if cold and unavailable) and swaps the `og:`/`twitter:`/title/description tags; title, `Sáb 19 dic · 7:00 pm · district · S/ 15`, banner or sport photo; private, missing, past (> 3 h) events and any error serve the generic page; tag logic in `functions/src/eventPreview.ts`; deploy functions first, check the function answers (curl its URL, expect 200 HTML), then deploy hosting, because the rewrite points to the function). Unit tests: `cd functions && npm test` (`node --test` via `tsx`). Emulator tests: `cd functions && npm run test:emulator` (needs Java; runs `functions/emulator-tests/`: `cancel`, `join` (callable logic, incl. join → cancel → rejoin), `organizer` (credit review, cancel/remove event, check-in) and `reminders` (push sending with a fake sender), `gallery` (`syncAlbum` and `setAlbumCover`), `rules` (`firestore.rules` incl. the known open holes), `backfill` (script) and `trigger` (`mirrorPublicEvent` and `onGalleryPhotoWritten` through the Functions emulator), in three emulator runs because the backfill test needs a clean database).

### Recurring events (create flow)

"Crear evento" has a **Repetir** dropdown: *No repetir* or 2 to 8 weekly events in total (`kMaxOccurrences`). `SessionService.createSessionTemplate(template, occurrences:)` writes the template and all the live sessions in one batch (`weeklyOccurrences`: the same weekday and clock time every 7 days, the first event's duration, same price, seats, minimum and place). The copies share the template (`templateId`), are independent events (cancel, check in, waitlist each on its own) and each passes the same rules as a single create. The ops script `functions/scripts/createRecurringEvents.ts` (CSV, deterministic ids) stays for bulk, scheduled creation.

### Attendance policy (no-shows)

Published at `/politica-asistencia` (`AttendancePolicyScreen`, open to guests; text in `attendancePolicyLines`, numbers in `lib/utils/attendance_policy.dart`, equal to `functions/src/attendancePolicy.ts`). Linked from Perfil (which also shows the user's count and any pause), the join bar and the push messages.

- **Recording:** `recordAttendance` (hourly, `runAttendance`) looks at events whose end was 6 to 48 h ago (the 6 h grace lets the organizer finish taking attendance). Only when the organizer took attendance (at least one ticket is `used`: roster check-in or QR) does a player with a still-`valid` ticket count as absent. One record per (event, player) at `users/{uid}/noShows/{eventId}`.
- **Consequences:** the 2nd no-show in 90 days sends a warning push; the 3rd (and later) sets `users/{uid}.blockedUntil` to now + 14 days (never shortening an existing pause) and sends a push. `joinSession` and `joinWaitlist` refuse a paused user ("No puedes unirte a nuevos eventos hasta el …"); events they already joined stay. No saldo penalty.
- **Dispute:** marking the player present afterwards (`checkInPlayer`, or a staff QR scan via the `forgiveOnScan` trigger) deletes that record (`forgiveNoShow`; undoing the last check-in of an event forgives every player of it, `retractAttendance`; the warning and block pushes go once per event and player) and lifts the pause when fewer than 3 remain.
- Rules: `blockedUntil` cannot be changed by a client; `noShows` is read-only to its owner.

### Minimum players (auto-cancel)

An organizer can set an optional **Mínimo de jugadores** when creating an event (`minPlayers`, validated by `minPlayersError`: whole number ≥ 2, at most the maximum, and the event must start 25 h or more ahead, because the check is not run later). The event page tells everyone the rule and how many are missing (`minPlayersNote`).

- **Check:** `autoCancelUnderfilled` (scheduled every 10 min, `runAutoCancel`) looks at events starting in the hour after the 24 h mark (22 h < time left ≤ 24 h, around the free-cancel deadline; `minPlayersPolicy.ts`). If `players < minPlayers` it cancels with the same transaction as the organizer's "Cancelar evento" (`cancelEventTx` in `organizer.ts`): every player is refunded in full, tickets and the waitlist are deleted, late cancellers are paid back, the event is deleted. The underfilled test is repeated inside the transaction, so a late join wins. Someone who cancels inside the window (no refund) **still counts** until they are paid back, so leaving cannot force the cancel and walk away refunded. A minimum above `maxPlayers` is ignored by the server. About 12 runs fall in the window, so a short outage is harmless; an event created inside the last 22 h is never checked. If a cancel fails the scheduled run throws, so it shows as failed in the logs and is retried while the event is still in the window. A creator who is also a player gets one message (the organizer one). A seat held for the waitlist does not count as a player.
- **Messages** (push, once per person via `claim`): players "Evento cancelado… Te devolvimos S/ X", waitlisted people "No se te cobró nada", the creator "Cancelamos tu evento". The ledger note says "por falta de jugadores".
- Decisions: deadline 24 h before the start (not configurable per event); the minimum is optional and off by default.

### Waitlist

A full event shows **Unirme a la lista de espera** (`JoinWaitlist` → callable `joinWaitlist`). Joining is free: nothing is charged until a seat is offered and the person confirms. The balance is checked at join only so offers don't go to people who can't pay.

- **Offer:** when a seat frees (player cancel, organizer removal, a declined or expired offer), the same transaction marks the oldest `waiting` entry `offered` with `offerExpiresAt` = now + 30 min (never past the start) and the person gets a push ("Se liberó un cupo", `notifyOffer`). A live offer **holds** the seat: `joinSession` counts held seats as taken for everyone but the holder.
- **Confirm:** the holder taps *Confirmar y pagar*, which is `joinSession` (one transaction: debit, ledger, player, ticket, and the waitlist entry is deleted). **Decline / leave:** `LeaveWaitlist` → `leaveWaitlist`; a declined offer passes the seat on. **Expiry:** `expireWaitlistOffers` (every 10 min) drops entries past `offerExpiresAt` and offers the next person; until swept, an expired hold no longer blocks anyone.
- **Late cancel:** cancelling less than 24 h before the start is not refunded, but the spend is recorded in `lateCancels/{spendId}` (keyed by the spend, so cancel, rejoin, cancel again keeps every entitlement). When a waitlist fill happens (`joinSession` by someone who was on the list) the oldest unrefunded late canceller, never the filler, is paid back their spend (capped at the price, once per spend, push "Te devolvimos tu saldo"). The refund follows the waitlist fill, not the specific seat: totals balance, because the filler's payment funds it. If nobody is on the waitlist the cancel stays non-refundable. If the organizer cancels the event, late cancellers are paid back too and the waitlist is deleted.
- **UI:** the bottom bar of the event page shows waiting (with leave), a held seat (minutes left, confirm, decline) or the join button; `SessionDetailBloc` follows the user's own entry (`streamMyWaitlist`).
- **Rules of the line:** an offer goes to the first waiting person who still has the saldo (others keep their place and are skipped); nothing is offered once the event started; the list holds at most 50 people (`MAX_WAITLIST`); declining after the hold expired but before the sweep still offers the next person; a waiting user with a free seat just joins. `cleanupEnded` (in the same scheduled job) deletes waitlist and late-cancel rows of events that started 1 to 48 h ago.
- Push is at-most-once: if the function dies between the transaction and the send, the seat is still held and the app shows it; the hold then expires and passes on.
- Not built: organizers can't see the waitlist; no position number; no per-user limit on how many lists someone joins (entries are free and capped per event).

### Notifications (web push)

Foundation plus three messages, web only (Firebase Cloud Messaging; email is not built).

- **Opt in:** Perfil → "Avisos en el navegador" (`NotificationsCubit` → `NotificationService`). It asks the browser for permission, gets an FCM token with `AppConstants.webPushVapidKey` and stores it at `users/{uid}/fcmTokens/{token}` (rules: only the user, own tokens, fixed fields). The switch is hidden until the VAPID key is set. `web/firebase-messaging-sw.js` shows notifications while no tab is open; a click opens the link.
- **Send:** `functions/src/notify.ts` (`sendToUser`: every device of a user, dead tokens deleted; `claim`: `notificationsSent/{kind}_{id}` is created once, so a notification is never sent twice).
- **Messages** (copy in `reminderPolicy.ts`, Spanish):
  - `sendReminders` (scheduled every 10 min, `runReminders`): *Última hora para cancelar gratis* in the hour before the 24 h free-cancel deadline, and *Tu evento empieza pronto* in the last 2 h (not for players already checked in), to every player with a device; links to `/events/:id`. The claim is per (kind, event, player) and only taken when the player has a device, so a late enabler still gets it, one failed send never blocks the others, and a crash loses at most the player being sent.
  - `notifyCreditApproved` (`onDocumentUpdated('creditHistory/{id}')`): *Saldo aprobado* when a top-up goes pending → approved; links to `/profile`.
- **One browser, one account:** logout deletes this browser's token (`AuthBloc` → `NotificationService.disable`, best effort), and `claimDeviceToken` (trigger on a new token doc) deletes the same token under any other user, found through a collection-group query on the `token` field (index override in `firestore.indexes.json`). A rotated token is re-saved while the switch is on (`startRefreshSync`).
- **Open tab:** a push that arrives while a ProPlay tab is focused is shown as an in-app snackbar (`foregroundMessages`).
- No quiet hours or per-message preferences yet.

### Matchmaking

Implemented in `SessionService` (`getAllUpcomingSessions`, geohash helpers).

| Filter | Rule |
| --- | --- |
| Sport | Session `sport` must be in `user.sports` |
| Gender | Session `desiredGender == 'any'` **or** equals `user.gender` |
| Age | `minAge <= user.age <= maxAge` |
| Privacy | Public (`isPrivate == false`) plus the user's group sessions |
| Distance | Optional `maxDistanceKm`; geohash range query on `g`, then Haversine |

`g` / `l` are written only when lat/lng are present. Sessions without location drop out of radius queries.

More product context: [MATCHMAKING.md](MATCHMAKING.md), [MATCHMAKING_2.md](MATCHMAKING_2.md). Geo encoding: `lib/utils/geohash_utils.dart` (precision 6), background in [geofirestore.md](geofirestore.md).

### Credits

Live path is **manual Yape + super-user approval**. See [PAYMENT_SYSTEM.md](PAYMENT_SYSTEM.md).

Packages (`CreditPackage.packages`): 15 / S/17, 28 / S/32, 50 / S/57.

```
PurchaseCreditsScreen
  → YapeService.getYapeConfig()
  → user pays in the Yape app
  → CreditYapePurchaseRequested
  → creditHistory status=pending (balance unchanged)

CreditApprovalScreen (superUser) → CreditApprovalCubit → callable reviewCreditPurchase
  → approve: one transaction, only from status=pending: users.credits += amount, status=approved
  → reject: status=rejected, no credit
```

`StubPaymentService` is the unfinished automated path (the client-side `CreditPurchaseRequested` crediting was removed; `/payment/success` only shows a message). `PaymentService` is the interface for a future gateway. [PAYMENT_GATEWAY_MIGRATION_PLAN.md](PAYMENT_GATEWAY_MIGRATION_PLAN.md) and `lib/mp.dart` are not the production checkout.

### Tickets

1. Built by `TicketService.buildTicketForJoin` (pure) during join.
2. `MyTicketsBloc` streams the user's tickets.
3. `TicketDetailScreen` shows QR for `TicketUrlBuilder.buildValidationUrl`.
4. `/validate-ticket?id=&token=` → `ValidateTicketBloc`.
5. Validator must be the event creator, group owner, group `admin`, or `superUser` (`canManageEvent`). If the role or event lookup fails, the screen says so and asks to retry instead of showing "no permission".
6. `validateTicket` transaction: `valid` → `used` + `usedAt` + `validatedBy`. The rules allow this for the group owner/admin, the event's creator or a superUser; only from 15 min before the event start (`request.time >= liveSessions/{sessionId}.eventDate - 15 min`, read from the live session like `checkInPlayer`, not the ticket snapshot; no upper limit; `ValidateTicketScreen` shows a `CheckInHint` banner before then but keeps the button, the server decides, and a denial shows the opening time; `kCheckInLead` in `lib/utils/check_in_window.dart`, `CHECK_IN_LEAD_MS`, and the rule must match); undoing it is the `checkInPlayer` function, free any time.

---

## 9. Services cheat sheet

| Service | Owns |
| --- | --- |
| `AuthService` | Email/password, Google, reset, `authStateChanges` |
| `UserService` | User CRUD, profile image URL, user↔group links |
| `GroupService` | Group CRUD, codes, members, roles |
| `SessionService` | Templates, live sessions, matchmaking, join, `cancelParticipation` (callable), public events feed |
| `TicketService` | Ticket ids, streams, token lookup, validate |
| `CreditHistoryService` | Instant purchase transaction + pending Yape row |
| `YapeService` | Admin Yape config |
| `PaymentService` / `StubPaymentService` | Gateway interface / always-OK stub |
| `StorageService` | `profile_images/`, `group_images/`, `event_banners/` |
| `ReceiptUploadService` | Pick image + `session_receipts/{sessionId}/` |

Join runs in the `joinSession` callable (one server transaction: seat + debit + ledger + ticket). Credit approval runs in the `reviewCreditPurchase` callable (one transaction; a second approve fails with "ya fue revisada"). Old builds still approve from the client; the rules allow that only while the row is `pending`, so they can never credit an already-reviewed row. `reviewCreditPurchase` also rejects a row whose `creditAmount` exceeds `amountPaid`.

---

## 10. UI map

| Screen | Role |
| --- | --- |
| `LoginScreen` / `RegistrationScreen` | Auth + optional group code |
| `HomeScreen` | Public events feed (`EventsFeedView`), groups, wallet, profile-setup dialog, GPS |
| `EventsFeedScreen` / `EventScreen` | `/events` feed and `/events/:id` (guests get `PublicEventScreen`, `publicEvents` only) |
| `CreateGroupScreen` | Name + one sport |
| `GroupDetailScreen` (+ loader) | Members, create session, info/edit |
| `GroupEditScreen` / `GroupInfoScreen` | Edit image/name/sport; public info |
| `CreateSessionScreen` | 3-step wizard |
| `SessionDetailScreen` | Join / cancel (refund dialog), players, ticket, map |
| `EventsFeedScreen` / `EventsFeedView` | Public feed with filters (also embedded at the top of Home) |
| `PublicEventScreen` | Read-only public event for guests |
| `SessionMapScreen` | Google Map pin |
| `EditProfileScreen` | Name + photo |
| `PurchaseCreditsScreen` | Yape wizard |
| `PaymentSuccess/Pending/Failure` | Gateway return placeholders |
| `MyTicketsScreen` / `TicketDetailScreen` | "Mis partidos": upcoming (with free-cancel deadline) and past games (`splitTickets`), ticket QR |
| `ValidateTicketScreen` | Staff check-in |
| `CreditHistoryScreen` | User ledger (direct Firestore) |
| `CreditApprovalScreen` | Super-user queue of pending Yape top-ups: approve / reject (`CreditApprovalCubit`) |

Shared widgets: `AppShell`, `AppTopBar`, `AppBottomNav`, `GroupEventsRow` ("De tus grupos" on Home), `Brand`, `WalletIndicator` (balance in S/, plus Yape top-ups awaiting approval via `PendingCreditsCubit`), `ShareEventButton` (WhatsApp, Facebook, copy link; system share sheet via `share_plus` on Android/iOS only), `UpcomingEvents`, `CachedImage` (`PlatformCachedImage`), `LocationPicker`, `StepIndicator`.

---

### Theming

Design rules (tokens, layout caps, components, imagery, do and don't) live in [DESIGN.md](DESIGN.md); this section only records how the pieces are wired.

The app is dark only. `lib/theme/app_theme.dart` exposes `AppTheme.dark` (used by both `MaterialApp`s in `lib/main.dart`) and `lib/theme/app_colors.dart` holds palette values the `ColorScheme` cannot (hero gradient, muted text, success/warning). Screens read colors and text styles from `Theme.of(context)`; do not add hard-coded colors. Deliberate exception: the QR background on ticket screens stays white so it scans.

Typography: headings (`headlineMedium`, `headlineSmall`, `titleLarge`) use the bundled Barlow Condensed family (`assets/fonts/`, SIL OFL, `kDisplayFont`); body, labels and buttons stay on the default font. No runtime font fetching.

Event UI: `EventCard` (feed; banner on the left, sport photo fallback, seat progress, hover on web, two columns above mobile), `EventHero` and `EventBottomBar` (shared by `PublicEventScreen` and `SessionDetailScreen`: hero image with title, fixed action bar). Date and seat copy come from the pure helpers in `lib/utils/event_format.dart` (`eventWhenLabel`, `seatsInfo`).

## 11. Platforms, Firebase, maps

| Platform | Config |
| --- | --- |
| Android | `android/app/google-services.json`, Maps key + location perms + `proplay://` in `AndroidManifest.xml` |
| iOS | `ios/Runner/GoogleService-Info.plist`, bundle `com.proplayapp.proplay`, Google client URL scheme, `proplay` URL scheme, photo/camera/location usage strings |
| Web | `lib/firebase_options.dart` `web` options, Maps JS in `web/index.html`, Hosting in `firebase.json` |

Do not hand-edit `lib/firebase_options.dart` or the native Google service files. Re-run FlutterFire if apps change.

Storage layout:

```
profile_images/profile_{uid}.jpg
group_images/group_{groupId}.jpg
event_banners/{groupId}/{timestamp}.jpg   # optional event banner (bytes upload, works on web)
session_receipts/{sessionId}/receipt_{uid}_{ts}.jpg
```

`cors.json` exists at repo root for Storage CORS on web.

Hosting: `public: build/web`, rewrites `/events/* → eventPage` (function) and SPA `** → /index.html`. Public ticket links assume [https://proplayapp.com](https://proplayapp.com).

---

## 12. How to add things

### New screen

1. `lib/screens/{name}_screen.dart`.
2. If it has non-trivial state, add `lib/bloc/{name}/`.
3. Register a `GoRoute` in `main.dart` unless it is a throwaway overlay.
4. Navigate with `context.pushNamed` / `context.go`.
5. Update the routing table in **this file**.

### New BLoC

1. Folder `lib/bloc/{name}/` with event, state (`Equatable`), bloc.
2. Inject services in the constructor.
3. Provide it where the subtree needs it (`BlocProvider` on the screen or a loader).
4. UI: events in, states out.

### New Firestore collection

1. Model with `toMap` / `fromMap` (and `fromDocument` if useful).
2. Service for all reads/writes.
3. BLoC between UI and service.
4. Document the collection in §7.
5. Remember console indexes (not in git). Rules: edit `firestore.rules` and deploy.

### New auth capability

1. `AuthService` method.
2. Event on `AuthBloc`.
3. State if the UI needs a new branch.
4. Dispatch from the screen via `BlocListener` for errors.

---

## 13. Testing and quality

```bash
flutter analyze
flutter test
```

The counter template test was removed. CI (GitHub Actions) runs `.github/workflows/flutter.yml` (analyze, `flutter test`, web build) and `.github/workflows/functions.yml` (functions build, unit tests, emulator suite incl. rules) on every PR; deploys stay manual.

Intended direction (from project guidelines):

- Unit-test BLoCs with mocked services (event → state).
- Widget-test screens with a fake `AuthBloc` / router.
- Transaction-sensitive paths (`joinSession`, `validateTicket`, credit approval) deserve focused service tests.

`analysis_options.yaml` includes `package:flutter_lints/flutter.yaml`. `flutter_lints` is commented out in `pubspec.yaml` — if analyze complains it is missing, add it back as a dev dependency.

---

## 14. Known pitfalls (read before you change money or seats)

1. **Credits are a string on the user**, a double on the ledger. Always go through `UserModel.formatCredits` / `creditsValue`.
2. **Every money or seat write is a callable** (`joinSession`, `joinWaitlist`, `leaveWaitlist`, `cancelParticipation`, `reviewCreditPurchase`, `cancelEvent`, `removePlayer`). The rules deny client writes to `users.credits`, `players` / `playerCount`, tickets (except staff validation) and `creditHistory` (except a user's own pending Yape top-up), and a `liveSessions` delete. An owner may not change `costPerPlayer` once players joined, because refunds are capped at the current price. Event limits (rules on `liveSessions`): once anyone holds a seat the start and end time are frozen (to reschedule, cancel and create a new event: everyone is refunded) and `minPlayers` can only be lowered or removed; `maxPlayers` is required and 1 to 60 (a cancel refunds everyone in one transaction: 4 writes per player, up to 50 for the waitlist, 1 for the event and 5 per late canceller, so about 291 plus the late cancellers at 60) and never below the people who joined; `minPlayers`, when present, is a whole number from 2 up to the maximum. The recurring-events script (`functions/src/recurringEvents.ts`, admin SDK) rejects a maximum over 60 too. Lowering the maximum to the player count while a waitlist seat is held can make that person's confirm fail; offers expire in 30 minutes. The create form uses the same cap (`kMaxPlayersLimit`).
3. **Players live on the live session document.** Large games will hit document size / contention. A players subcollection (as in `docs/sessions.md`) is the eventual fix.
4. **Two membership models.** Subcollections are source of truth. Do not revive `streamUserGroups` without writing `groups.members[]`.
5. **Duplicate sport lists** in `HomeScreen`, `CreateGroupScreen`, `GroupEditScreen`. Extract a constant before adding a sport.
6. **Owner checks disagree** across session detail vs ticket validation.
7. **Rules and functions are in git but deployed by hand** (`firestore.rules`, `functions/`). Deploy order: functions → backfill → hosting → rules (see README). Rules go last because they deny every client write the callables replaced: an app build older than the callables stops working once they are live. The `mirrorPublicEvent` trigger region must equal the Firestore location (`southamerica-east1`). Before the first deploy of the locked rules, run `functions/scripts/auditLedger.ts` (read-only) and review any `creditHistory` row it flags.
8. **`PaymentService` is a stub.** Do not hook a real card form to `CardDetails` (PCI). Use a gateway SDK / redirect.
9. **Mixed navigation.** Deep links only work for GoRouter paths.
10. **API keys in client files** (`AppConstants`, manifests, `web/index.html`) are expected for Maps but should be restricted by bundle id / HTTP referrer in Google Cloud.
11. **`creditHistory` streams require a composite index** (`userId` + `createdAt`). Create it from the console error link if queries fail.
12. **Geohash queries** fan out by range × gender × sport. Keep radius and sport count bounded.

---

## 15. Current status

### Shipped

- Email/password + Google auth, password reset, profile image
- Groups: create, join by code, roles, edit, delete
- Session templates + first live session, 3-step create with map picker
- Matchmaking by sport, gender, age, distance
- Yape credit purchase + super-user approval
- Credit spend on join + ledger
- Tickets + QR validation URL
- Public events feed (guests) + cancel with full refund 24 h or more before kickoff (Cloud Function)
- Responsive mobile / desktop chrome
- Web hosting SPA

### Incomplete or leftover

- Automated payment gateway (interface + stub + MP sample prefs + payment result routes)
- Recurring sessions (`docs/sessions.md`)
- Refunds when an organizer deletes a session or an admin removes a player
- Email verification
- Locking down `users.credits` / `liveSessions` update rules
- Real test suite
- Aligning all navigation on GoRouter
- Extracting admin screens off raw Firestore

---

## 16. Related docs

| File | Use |
| --- | --- |
| [../README.md](../README.md) | Setup and first-week onboarding |
| [PAYMENT_SYSTEM.md](PAYMENT_SYSTEM.md) | Live Yape flow |
| [PAYMENT_GATEWAY_MIGRATION_PLAN.md](PAYMENT_GATEWAY_MIGRATION_PLAN.md) | Future gateway |
| [MATCHMAKING.md](MATCHMAKING.md) / [MATCHMAKING_2.md](MATCHMAKING_2.md) | Matching product notes |
| [multi_step_session_creation.md](multi_step_session_creation.md) | Create-session wizard |
| [sessions.md](sessions.md) | Early sessions design (partially superseded) |
| [geofirestore.md](geofirestore.md) | Geohash query background |
| [notes/join-session-server-side.md](notes/join-session-server-side.md) | Future work: move join + credit approval server-side and tighten rules |
| [map_picker.md](map_picker.md) | `map_location_picker` vendor notes |
| [superpowers/specs/2026-12-23-map-dark-theme-design.md](superpowers/specs/2026-12-23-map-dark-theme-design.md) | Location picker theme and layout (`LocationPicker`, `PickerLayout`, `map_theme.dart`) |
| [reporte.md](reporte.md) / [reporte_pasarela.md](reporte_pasarela.md) | Spanish stakeholder reports |

---

When you change a flow or collection, update the matching section above and bump the "Last reviewed" date at the top.
