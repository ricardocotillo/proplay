# Plan: Open Events (events without a group)

## Summary
A `superUser` can create an **open event** (no group, always public) from a visible "Crear evento" entry point, in addition to creating events inside a group. Same create flow, `groupId: ''`; one new Firestore-rules branch; the permission check lives in one function per side so it can be opened to all users later.

## User Story
As a verified organizer (`superUser`), I want to create an event straight from the app without making a group first, so that I can start organizing in one or two steps.

## Problem → Solution
Creating an event needs: create group → enter group → events → create. New organizers do not know this → `/create-event` opens the same form with no group; the entry point is visible on Explorar / Mis partidos / desktop top bar.

## Metadata
- **Complexity**: Medium
- **Source PRD**: `docs/superpowers/specs/2026-12-16-open-events-without-group-design.md` (design spec, not a PRD)
- **PRD Phase**: N/A
- **Estimated Files**: 17 (2 new, 15 updated)

---

## UX Design

### Before
```
Grupos → Crear grupo → entrar al grupo → "Crear +" → form (sport = group's sport)
```

### After
```
Explorar / Mis partidos / top bar (superUser): [Crear evento]
   └─ bottom sheet: "Evento abierto" (público, sin grupo) → /create-event
                    "En uno de mis grupos"                → /groups (then "Crear +" as today)
/create-event: same 3 steps (Ubicación, Fecha, Detalles)
   Detalles adds a "Deporte" selector (no group to take it from), no "Evento privado" checkbox
   success → back to where it came from, or '/'
```

### Interaction Changes
| Touchpoint | Before | After | Notes |
|---|---|---|---|
| Entry to create | Only inside a group page | `CreateEventButton` for superUser in AppTopBar, Home AppBar, Mis partidos AppBar | Hidden for non-superUser |
| Form sport | From the group | Selector with `kSports` when group is empty | Group form unchanged |
| Private checkbox | Always shown | Hidden for open events (forced `false`) | |
| Success | `groupPath(groupId)` | `/` when open | |

---

## Mandatory Reading

| Priority | File | Lines | Why |
|---|---|---|---|
| P0 | `firestore.rules` | 8-36, 240-340, 365-415 | Group helpers, sessionTemplates and liveSessions rules, ticket rules that call group helpers |
| P0 | `lib/screens/create_session_screen.dart` | 25-140, 215-300, 340-400, 690-725 | Form: group load, `_allowed`, `_group!.sport`, submit, private checkbox |
| P0 | `lib/utils/manage_event.dart` | all | `canManageEvent`, `canCreateEvent` (the single client gate) |
| P0 | `lib/services/session_service.dart` | 36-122 | Template + live sessions creation (`creatorId` already written) |
| P1 | `lib/main.dart` | 240-275, 330-357 | Route table, `adminRedirect` wiring |
| P1 | `lib/utils/auth_redirect.dart` | all | `adminRedirect` (superUser-only routes) |
| P1 | `lib/utils/shell_nav.dart` | 45-75 | `activeSection`, `showsBottomNav` |
| P1 | `lib/widgets/app_top_bar.dart` | 14-75 | Desktop bar, where the button goes |
| P1 | `lib/screens/home_screen.dart` | 112-160 | Mobile AppBar actions on Explorar |
| P1 | `lib/screens/my_tickets_screen.dart` | 25-40 | AppBar of Mis partidos |
| P1 | `lib/services/group_service.dart` | 248-264 | `getMemberRole` (`.doc('')` throws) |
| P1 | `lib/bloc/create_session/create_session_bloc.dart` | 20-50 | Banner upload keyed by `template.groupId` |
| P2 | `functions/emulator-tests/rules.test.mjs` | 1-60, 112-135, end | Test harness: `t()`, seeding, `as(uid)` |
| P2 | `functions/src/publicEvents.ts` | all | Already tolerates empty `groupId` |

## External Documentation
No external research needed — feature uses established internal patterns.

---

## Patterns to Mirror

### SINGLE_GATE (client)
// SOURCE: lib/utils/manage_event.dart:15-18
```dart
bool canCreateEvent({required bool superUser, required String? groupRole}) =>
    superUser && (groupRole == 'owner' || groupRole == 'admin');
```

### ROUTE_GATE
// SOURCE: lib/utils/auth_redirect.dart (end of file)
```dart
String? adminRedirect({required bool superUser, required String location}) {
  if (location == '/credit-approval' && !superUser) return '/';
  return null;
}
```

### PATHS
// SOURCE: lib/utils/app_paths.dart:8
```dart
String createEventPath(String groupId) => '/group/$groupId/create-event';
```

### RULES_HELPERS
// SOURCE: firestore.rules:15-24
```
function isGroupMember(groupId) {
  return signedIn()
    && exists(/databases/$(database)/documents/groups/$(groupId)/members/$(request.auth.uid));
}
```

### LIVE_SESSION_CREATE
// SOURCE: firestore.rules:293-299
```
allow create: if signedIn() && isGroupOwner(request.resource.data.groupId)
  && request.resource.data.get('playerCount', 0) == 0
  && request.resource.data.get('players', []).size() == 0
  && request.resource.data.get('creatorId', request.auth.uid) == request.auth.uid
  && validMax(request.resource.data.get('maxPlayers', 0))
  && validMin(request.resource.data);
```

### RULES_TEST
// SOURCE: functions/emulator-tests/rules.test.mjs:127,133
```js
await t('owner can still create a session for their group', () => assertSucceeds(setDoc(doc(owner, 'liveSessions/new1'), {groupId: 'g1', isPrivate: false, costPerPlayer: 5, maxPlayers: 10})));
await t('non-owner cannot create a session for a group they do not own', () => assertFails(setDoc(doc(bob, 'liveSessions/new2'), {groupId: 'g1', isPrivate: false})));
```

### DART_TEST
// SOURCE: test/app_paths_test.dart:6-12
```dart
test('paths are the router URLs', () {
  expect(createEventPath('g1'), '/group/g1/create-event');
});
```

### BANNER_UPLOAD
// SOURCE: lib/services/storage_service.dart:57-61
```dart
Future<String> uploadEventBanner(String groupId, XFile file) async {
  final ref = _storage.ref().child('event_banners/$groupId/$ts.jpg');
```

---

## Files to Change

| File | Action | Justification |
|---|---|---|
| `firestore.rules` | UPDATE | Group helpers return false for `''`; open-event branch on `sessionTemplates` and `liveSessions`; `canCreateOpenEvent()` helper |
| `functions/emulator-tests/rules.test.mjs` | UPDATE | Open-event rules tests |
| `lib/utils/manage_event.dart` | UPDATE | `canCreateOpenEvent` (single gate) |
| `lib/utils/app_paths.dart` | UPDATE | `createEventPath([groupId])` → `/create-event` when empty |
| `lib/utils/auth_redirect.dart` | UPDATE | `adminRedirect`: `/create-event` superUser only |
| `lib/utils/shell_nav.dart` | UPDATE | `/create-event` belongs to `explore` |
| `lib/services/group_service.dart` | UPDATE | `getMemberRole('')` returns null |
| `lib/services/storage_service.dart` | UPDATE | Banner path for open events |
| `lib/bloc/create_session/create_session_bloc.dart` | UPDATE | Pass the storage owner key |
| `lib/screens/create_session_screen.dart` | UPDATE | Open mode: no group load, sport selector, no private checkbox, return target |
| `lib/main.dart` | UPDATE | `/create-event` route |
| `lib/widgets/create_event_button.dart` | CREATE | Button + bottom sheet (open / in a group) |
| `lib/widgets/app_top_bar.dart` | UPDATE | Show button for superUser |
| `lib/screens/home_screen.dart` | UPDATE | Show button in mobile AppBar actions |
| `lib/screens/my_tickets_screen.dart` | UPDATE | Show button in AppBar actions |
| `test/open_event_test.dart` | CREATE | Gate, paths, redirect, nav tests |
| `test/app_paths_test.dart`, `test/shell_nav_test.dart`, `test/auth_redirect_test.dart` | UPDATE | New cases |
| `docs/ARCHITECTURE.md`, `CLAUDE.md`, `AGENTS.md` | UPDATE | Routes table, §7 open-event marker |

## NOT Building
- Creation by non-`superUser` users (later, one gate edit).
- Free-only or capped-price events for unverified users.
- Changes to groups, membership, payouts, or Cloud Functions (they already tolerate `groupId: ''`).
- Open option in the CSV `recurringEvents` script.
- A group picker inside `/create-event` (the sheet sends group events to `/groups`).

---

## Step-by-Step Tasks

### Task 1: Rules — group helpers tolerate an empty `groupId`
- **ACTION**: Edit `isGroupMember`, `isGroupOwner`, `isGroupStaff` and the local `isGroupOwnerOrAdmin` (tickets block, ~line 368).
- **IMPLEMENT**: Add `&& groupId != ''` right after `signedIn()` in each, so `groups//members/..` is never evaluated (invalid path would error).
- **MIRROR**: RULES_HELPERS.
- **GOTCHA**: Tickets and liveSessions of an open event have `groupId == ''`, and read rules call these helpers (`liveSessions` read: `isGroupMember(resource.data.groupId)`; tickets read: `isGroupOwnerOrAdmin(...)`). Do not rely on `||` swallowing the error. Legacy docs with a *missing* `groupId` keep behaving as before.
- **VALIDATE**: existing rules tests still pass (Task 3).

### Task 2: Rules — open-event branch
- **ACTION**: Add helper `canCreateOpenEvent(data)` and use it in `sessionTemplates` and `liveSessions`.
- **IMPLEMENT**:
  ```
  // Open event: no group, public, by a verified organizer, as its creator.
  // To open creation to every user, replace isSuperUser() here (and in canCreateOpenEvent, Dart).
  function isOpenEventByCreator(d) {
    return d.get('groupId', null) == ''
      && d.get('isPrivate', true) == false
      && d.get('creatorId', '') == request.auth.uid;
  }
  function canCreateOpenEvent(d) { return isSuperUser() && isOpenEventByCreator(d); }
  ```
  - `sessionTemplates`: `create` → `(canCreateOpenEvent(request.resource.data) || isGroupOwner(request.resource.data.groupId))` (open branch first). `read, update, delete` for open templates: `resource.data.get('groupId','x') == '' && resource.data.get('creatorId','') == request.auth.uid`.
  - `liveSessions` create: same OR on the first line; keep the seat, `creatorId`, `validMax`, `validMin` lines unchanged.
  - `liveSessions` update: `(isGroupOwner(resource.data.groupId) || (isOpenEventByCreator(resource.data) && isSuperUser()))`, and for open events `request.resource.data.isPrivate == false`. Keep the immutable-field and frozen-price/date rules untouched.
  - `liveSessions` read already allows `isPrivate == false` and creator.
- **MIRROR**: LIVE_SESSION_CREATE.
- **GOTCHA**: `creatorId` is required for open events (the create rule's current default `get('creatorId', request.auth.uid)` is too loose here, hence `get('creatorId', '')`). `delete` stays `false` (cancelEvent). Keep the group branch for non-superUsers exactly as it is.
- **VALIDATE**: Task 3 tests.

### Task 3: Rules tests
- **ACTION**: Seed `users/su1` `{superUser: true, credits: '0.00'}` in `rules.test.mjs`; add tests before `await env.cleanup()`.
- **IMPLEMENT** (use `t()` and `as(uid)`):
  - superUser creates open template and liveSession (`groupId: ''`, `isPrivate: false`, `creatorId: 'su1'`, `maxPlayers: 10`, `costPerPlayer: 5`) → succeeds.
  - Normal user (`bob`) same → fails.
  - superUser with `isPrivate: true` → fails; with `isPrivate` missing → fails.
  - superUser with `creatorId: 'bob'` or missing → fails.
  - superUser with players seeded → fails.
  - Creator updates title of own open event → succeeds; sets `groupId: 'g1'` → fails; sets `isPrivate: true` → fails; non-creator updates → fails.
  - Guest reads `publicEvents`, signed-in reads an open liveSession → succeeds; guest cannot read the liveSession.
  - Creator reads a ticket of an open event (seed one with `groupId: ''`, `sessionId` = open session) → succeeds; another user → fails; creator can validate it (`status: 'used'`) inside the window.
  - Existing group-owner create/update tests remain green.
- **MIRROR**: RULES_TEST.
- **GOTCHA**: Put the seeding in the first `withSecurityRulesDisabled` block (rules tests seed up front).
- **VALIDATE**: `(cd functions && npm run test:emulator)` — all rules tests pass.

### Task 4: Client gate, paths, redirect, nav
- **ACTION**: Edit four util files.
- **IMPLEMENT**:
  - `manage_event.dart`: `bool canCreateOpenEvent({required bool superUser}) => superUser;` with a comment pointing at the rules helper.
  - `app_paths.dart`: `String createEventPath([String? groupId]) => (groupId == null || groupId.isEmpty) ? '/create-event' : '/group/$groupId/create-event';`
  - `auth_redirect.dart`: in `adminRedirect`, `if ((location == '/credit-approval' || location == '/create-event') && !superUser) return '/';` Guests: `authRedirect` already sends them to login (not an open route).
  - `shell_nav.dart` `activeSection`: add `location == '/create-event'` to the `explore` branch.
- **MIRROR**: SINGLE_GATE, ROUTE_GATE, PATHS.
- **GOTCHA**: `createEventPath('g1')` must keep returning the group path (existing tests and `groups_sessions_screen.dart`).
- **VALIDATE**: Task 9 tests.

### Task 5: Service guards and banner path
- **ACTION**: Edit `GroupService`, `StorageService`, `CreateSessionBloc`.
- **IMPLEMENT**:
  - `getMemberRole`: `if (groupId.isEmpty) return null;` first line (session detail and ticket validation call it with `''` for open events; `.doc('')` asserts).
  - `uploadEventBanner(String ownerKey, XFile file)`: rename the param only; path stays `event_banners/$ownerKey/$ts.jpg`.
  - `CreateSessionBloc._onCreateSessionTemplate`: `template.groupId.isEmpty ? 'open/${template.creatorId}' : template.groupId` as the key.
- **GOTCHA**: Storage rules are not in git and allow signed-in writes to `event_banners/**`; no change needed.
- **VALIDATE**: `flutter analyze`; Task 9.

### Task 6: Create form in open mode
- **ACTION**: Edit `CreateSessionScreen` / `_CreateSessionContentState`.
- **IMPLEMENT**:
  - `bool get _isOpen => widget.groupId.isEmpty;`
  - `initState`: if open, set `_isLoadingGroup = false`, `_allowed = canCreateOpenEvent(superUser: context.currentUser?.superUser == true)` (needs `context`, so do it in `didChangeDependencies` or a post-frame call; do not call `_loadGroup`). Otherwise `_loadGroup()` as today.
  - New state `String? _sport;` and, when open, a `DropdownButtonFormField<String>` over `kSports` (`display`/`value`) in step 3 (use the existing field decoration style, required validator "Selecciona un deporte"). Never add a local sport list.
  - Submit: replace the group-sport check with: sport = `_isOpen ? _sport : _group?.sport`; if empty show the existing snackbar style message; `groupId: widget.groupId`; `isPrivate: _isOpen ? false : _isPrivate`; `sport: sport`.
  - Hide the `CheckboxListTile` "Evento privado" when `_isOpen`.
  - Close/back/success navigation: replace the three `groupPath(widget.groupId)` fallbacks with `_isOpen ? '/' : groupPath(widget.groupId)`; the "not allowed" message for open mode: "Publicar eventos está disponible para organizadores verificados." and the button goes to `/`.
- **MIRROR**: existing screen code; theme colors only (`AppColors`, `Theme.of(context)`), no hard-coded colors.
- **GOTCHA**: `_group` is null in open mode; every `_group!` use must be removed or guarded (lines ~233, ~281).
- **VALIDATE**: `flutter analyze`; manual run (Task 11).

### Task 7: Route
- **ACTION**: In `lib/main.dart`, inside the `ShellRoute` routes (next to `create-group`), add:
  ```dart
  GoRoute(
    path: '/create-event',
    name: 'create-event-open',
    builder: (context, state) => const CreateSessionScreen(groupId: ''),
  ),
  ```
- **GOTCHA**: Route name must differ from the existing `create-event` (child of `group/:id`). The path is top-level with a leading slash like the others; confirm how siblings such as `/create-group` are declared at lines ~230-240 and copy that.
- **VALIDATE**: `flutter analyze`; `adminRedirect` test.

### Task 8: Entry point widget and placement
- **ACTION**: Create `lib/widgets/create_event_button.dart`; use it in three places.
- **IMPLEMENT**:
  - `CreateEventButton` (StatelessWidget): returns `SizedBox.shrink()` unless `context.watchUser?.superUser == true`; a `FilledButton.icon` (desktop top bar) or `IconButton`/`TextButton` (AppBar) labelled "Crear evento" that opens `showModalBottomSheet` with two `ListTile`s: "Evento abierto" (subtitle "Público, sin grupo") → `context.push<bool>(createEventPath())`; "En uno de mis grupos" → `context.go('/groups')`.
  - Place in `AppTopBar` row before `WalletIndicator`, in `HomeScreen` mobile `AppBar.actions`, and in `MyTicketsScreen` `AppBar.actions`.
  - Copy in Spanish; colors from theme.
- **MIRROR**: `WalletIndicator` usage in `app_top_bar.dart:61-63`; imports order Flutter → packages → `package:proplay/...`.
- **GOTCHA**: `context.watchUser` (rebuild on auth change). Bottom sheet closes before navigating (`Navigator.pop` then push).
- **VALIDATE**: widget test (Task 9) and manual run.

### Task 9: Dart tests
- **ACTION**: Add `test/open_event_test.dart`; extend `app_paths_test.dart`, `shell_nav_test.dart`, `auth_redirect_test.dart`.
- **IMPLEMENT**:
  - `canCreateOpenEvent(superUser: true/false)`.
  - `createEventPath()` → `/create-event`; `createEventPath('')` → `/create-event`; `createEventPath('g1')` unchanged.
  - `adminRedirect(superUser: false, location: '/create-event')` → `/`; true → null.
  - `authRedirect(loggedIn: false, location: '/create-event', target: '/create-event')` → login with `from`.
  - `activeSection('/create-event')` → `explore`; `showsBottomNav('/create-event')` false.
  - `CreateEventButton` hidden for a non-superUser (only if an existing test provides a user-injection pattern; otherwise skip and cover manually).
- **MIRROR**: DART_TEST.
- **VALIDATE**: `flutter test`.

### Task 10: Docs
- **ACTION**: Update `docs/ARCHITECTURE.md` (routes table near line 128: add `/create-event`; §7: `groupId: ''` marks an open event on `sessionTemplates`/`liveSessions`/`publicEvents`; note the single gate), and the Primary routes line in `CLAUDE.md` and `AGENTS.md` (line 93 in both, keep in sync).
- **GOTCHA**: Product copy stays Spanish; docs English.
- **VALIDATE**: `grep -n "create-event" docs/ARCHITECTURE.md CLAUDE.md AGENTS.md`.

---

## Testing Strategy

### Unit Tests
| Test | Input | Expected | Edge? |
|---|---|---|---|
| open gate | superUser false | false | |
| path | `createEventPath('')` | `/create-event` | yes |
| redirect | non-superUser on `/create-event` | `/` | |
| nav | `/create-event` | explore, no bottom bar | |
| rules: create open | superUser, public, creator | allow | |
| rules: create open | normal user | deny | |
| rules: `isPrivate: true` / missing | superUser | deny | yes |
| rules: foreign `creatorId` | superUser | deny | yes |
| rules: re-point `groupId` | creator update | deny | yes |
| rules: creator reads/validates ticket of open event | `groupId ''` | allow | yes |

### Edge Cases Checklist
- [ ] Empty `groupId` never reaches `.doc('')`
- [ ] Open event never private
- [ ] Non-superUser denied on route, button, and rules
- [ ] Guest on `/create-event` goes to login
- [ ] Permission denied on update of someone else's open event

---

## Validation Commands

### Static Analysis
```bash
flutter analyze
```
EXPECT: no new issues

### Unit Tests
```bash
flutter test
```
EXPECT: all pass

### Rules / Functions
```bash
(cd functions && npm run build && npm test && npm run test:emulator)
```
EXPECT: all pass (needs Java)

### Manual Validation
- [ ] As superUser: button visible on Explorar (mobile), Mis partidos (mobile), top bar (desktop); hidden for a normal user
- [ ] "Evento abierto" → form without group; choose sport; create; event appears in the feed `/events` and opens at `/events/:id`
- [ ] Join the open event from another account, cancel, organizer cancel/remove and check-in work (creator is organizer)
- [ ] "En uno de mis grupos" → `/groups`; the group flow is unchanged
- [ ] Navigating by URL to `/create-event` as a normal user redirects to `/`

---

## Acceptance Criteria
- [ ] All tasks completed
- [ ] Validation commands pass
- [ ] Rules and Dart tests written and passing
- [ ] Docs updated
- [ ] The only places that decide "who can create" are `canCreateOpenEvent` (Dart) and `canCreateOpenEvent` (rules)

## Completion Checklist
- [ ] No Firebase calls added to widgets
- [ ] Sports only from `kSports`
- [ ] No hard-coded colors; theme/`AppColors` only
- [ ] Spanish copy; English docs
- [ ] No scope additions beyond this plan

## Risks
| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Rules error on `groups//members` for `groupId ''` | High if unguarded | Open events unreadable by creator | Task 1 guards helpers + test of ticket read |
| Remaining `groupId` reads break on `''` | Medium | Crash in detail/validation | Task 5 guard; manual check of event detail, ticket validation, check-in |
| Rules deployed before app | Low | None (additive) | Deploy rules last as in README; `firestore.rules` must be diffed against the console first (CLAUDE.md) |
| Opening to all users later | Planned | Money risk | Out of scope; revisit free-only/verified rule then |

## Notes
- Cloud Functions need no change; `joinSession`, `cancelParticipation`, `organizer.ts`, `waitlist.ts` and `publicEvents.ts` already tolerate `groupId: ''`.
- Do not hand-run `firebase deploy` of rules from this plan; follow the README order.
