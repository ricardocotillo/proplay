# Plan: Group photo gallery

## Summary
Each group gets a members-only gallery: all photos, one album per past event and loose photos. Any member uploads (several at once) and deletes their own photos; owner/admin delete any and pick an album's cover. Album summaries (title, date, `photoCount`, cover) are server-maintained by a Firestore trigger and a callable. Privacy is enforced by Firestore and Storage security rules.

## User Story
As a group member, I want a gallery inside my group with albums per event and loose photos, so that we can look back at past events together.

## Problem → Solution
Groups have no place for photos (only one profile image) → `groups/{id}/photos` + `groups/{id}/albums` + Storage `group_gallery/`, a `/group/:id/gallery` screen, a trigger that keeps album counters and covers, and a `setAlbumCover` callable.

## Metadata
- **Complexity**: Large
- **Source PRD**: `docs/superpowers/specs/2026-12-17-group-photo-gallery-design.md` (design doc, not a PRD)
- **PRD Phase**: N/A
- **Estimated Files**: ~30 (16 new, 14 updated)
- **Delivery**: two milestones, each on its own branch and PR (see "Milestones")

---

## Milestones

Implement and ship in two pieces. M2 starts only after M1 is merged and its deploy checklist (Task 5c) is done, because the app needs the rules, indexes and functions to be live.

| | M1: backend and rules | M2: app |
|---|---|---|
| Tasks | 1, 2, 3, 4, 5, 5b, 5c | 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 |
| Branch (suggested) | `claude/group-photo-gallery-backend` | `claude/group-photo-gallery-app` (cut from `main` after M1 merges) |
| Files | `functions/**`, `firestore.rules`, `firestore.indexes.json`, `storage.rules`, `firebase.json`, docs for data model, functions, deploy | `lib/**`, `test/**`, route and feature docs |
| Verified by | `npm test`, `npm run test:emulator`, the rules validator | `flutter analyze`, `flutter test`, manual flow in the browser |
| Effect on users | none (additive: nothing uses it yet) | the "Galería" button appears |
| Deploy | functions, Storage rules, indexes, Firestore rules (diffed) | hosting (and mobile builds) |

M1 done when: all server tests pass, both rules files validate, and the user has deployed it and confirmed that profile photos, group photos and event banners still upload.
M2 done when: all Dart tests pass and the manual checklist passes against the deployed M1.

---

## UX Design

### Before
```
Group detail  [AppBar: Eventos | CODE]   -> members list only. No photos anywhere.
```

### After
```
Group detail  [AppBar: Galería | Eventos | CODE]
   |
   v  /group/:id/gallery
┌────────────────────────────────────────────┐
│ ← Galería                    [Subir fotos] │
│ ( Todas ) ( Álbumes ) ( Sueltas )          │
│                                            │
│ Álbumes:                                   │
│ ┌──────┐ ┌──────┐ ┌──────┐                 │
│ │cover │ │cover │ │cover │   cover + title │
│ │      │ │      │ │      │   + "12 fotos"  │
│ └──────┘ └──────┘ └──────┘   + date        │
│ Sin evento · 5   Pichanga 19 dic · 12 ...  │
│                                            │
│ Inside an album / Todas / Sueltas: grid of │
│ thumbnails, newest first, "load more".     │
│ Tap -> full-screen viewer (swipe, zoom,    │
│  [Eliminar] if allowed, [Usar como portada]│
│  for owner/admin)                          │
└────────────────────────────────────────────┘
Upload sheet: picks photos (multi-select) + dropdown "Álbum":
  "Sin evento" | events already started (newest first); inside an
  album the dropdown is preselected. Progress "Subiendo 3 de 8".
```

### Interaction Changes
| Touchpoint | Before | After | Notes |
|---|---|---|---|
| Group detail AppBar | "Eventos", code | + "Galería" | opens `/group/:id/gallery` |
| Album card | n/a | cover, title, count, date | one query on `albums` (live stream) |
| Viewer | n/a | swipe, zoom, delete, set cover | actions by role |
| Upload | n/a | multi-select, choose album, progress | photos compressed 1600 px / q80 |

---

## Mandatory Reading

| Priority | File | Lines | Why |
|---|---|---|---|
| P0 | `docs/superpowers/specs/2026-12-17-group-photo-gallery-design.md` | all | the approved design |
| P0 | `firestore.rules` | 1-40, 190-222, 283-300 | helpers `isGroupMember` / `isGroupStaff`, the `groups/{id}` block to extend, `liveSessions` read rule |
| P0 | `functions/src/publicEvents.ts` | all | trigger + pure-function pattern |
| P0 | `functions/src/changeDocument.ts` | all | small callable pattern (auth, validation, HttpsError Spanish copy) |
| P0 | `functions/src/organizer.ts` | 1-60 | `id()` helper, `callerOf`, role lookup via `groups/{g}/members/{uid}` |
| P0 | `functions/emulator-tests/cancel.test.mjs` | 1-70 | emulator test of a callable via `.run` |
| P0 | `functions/emulator-tests/rules.test.mjs` | 1-70 | rules test harness and seeding |
| P0 | `functions/emulator-tests/trigger.test.mjs` | 1-60 | trigger test via the Functions emulator |
| P0 | `lib/services/storage_service.dart` | 52-70 | bytes upload pattern (`uploadEventBanner`) |
| P0 | `lib/services/session_service.dart` | 124-166, 640-670, 718-730 | `getUpcomingSessions` (mirror for past), callable call + `callableError` |
| P0 | `lib/utils/error_message.dart` | all | `userMessage`, `callableError` |
| P1 | `lib/bloc/group_events/group_events_cubit.dart` + `test/group_events_cubit_test.dart` | all | state + fake-service test pattern (no `bloc_test` package) |
| P1 | `lib/bloc/group_detail/group_detail_bloc.dart` | 1-70 | bloc wiring |
| P1 | `lib/screens/group_detail_screen.dart` | 1-130 | AppBar actions, where the "Galería" button goes |
| P1 | `lib/main.dart` | 99-112, 252-290 | `RepositoryProvider`s, `group/:id` sub-routes |
| P1 | `lib/utils/app_paths.dart`, `lib/utils/manage_event.dart` | all | path helpers, client-side policy mirrored from server |
| P1 | `lib/widgets/cached_image.dart`, `lib/widgets/skeleton.dart`, `lib/theme/app_colors.dart`, `docs/DESIGN.md` | §1-3 | image widget, skeleton, tokens, layout rules |
| P2 | `lib/screens/group_edit_screen.dart` | 40-55 | `ImagePicker` usage |
| P2 | `firestore.indexes.json` | creditHistory entries | exact format of a `createdAt DESC, __name__ DESC` index |
| P2 | `README.md` | 150-166 | deploy order to update |

## External Documentation

| Topic | Source | Key Takeaway |
|---|---|---|
| Storage rules read Firestore | Firebase docs, "Storage security rules: firestore.get/exists" | `firestore.get(/databases/(default)/documents/...)` is available (live rules already use it in `isGroupStaff`). Each call is billed as a Firestore read. |
| Firestore `count()` | Firebase Admin SDK `Query.count()` | Returns `{count}` via `.get()`; works on the Firestore emulator. |
| `image_picker` multi | pub.dev `image_picker` | `pickMultiImage(maxWidth, maxHeight, imageQuality)`; on web the quality/size options apply when the browser plugin supports them. Verify on web; the 5 MB Storage cap is the backstop. |

---

## Patterns to Mirror

### TRIGGER_PATTERN
// SOURCE: functions/src/publicEvents.ts:27-54
```ts
// Trigger region must match the Firestore database location.
export const mirrorPublicEvent = onDocumentWritten(
  {document: 'liveSessions/{id}', region: 'southamerica-east1'},
  async (event) => {
    const db = getFirestore();
    const id = event.params.id;
    ...
```
Pure logic goes in a separate exported function (`buildPublicEvent`) with a plain `node --test` unit test (`functions/test/publicEvents.test.ts`).

### CALLABLE_PATTERN
// SOURCE: functions/src/changeDocument.ts:13-33 and functions/src/organizer.ts:17-28
```ts
export const changeDocument = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Debes iniciar sesión.');
  const uid = request.auth.uid;
  ...
  throw new HttpsError('invalid-argument', 'El documento no tiene un formato válido.');
```
```ts
const id = (v: unknown): v is string => typeof v === 'string' && v.length > 0 && !v.includes('/');
```
`setGlobalOptions({region: 'southamerica-east1'})` is in `functions/src/index.ts`; new exports go there.

### FUNCTION_ERROR_COPY
// SOURCE: functions/src/organizer.ts:49-52
```ts
throw new HttpsError('permission-denied', 'No tienes permiso para gestionar este evento.');
```
All error messages are Spanish and reach the user (`callableError` on the client).

### EMULATOR_CALLABLE_TEST
// SOURCE: functions/emulator-tests/cancel.test.mjs:1-60
```js
const {cancelParticipation} = req(FN + '/lib/cancelParticipation.js');
const call = (uid, id) => cancelParticipation.run({
  auth: uid ? {uid, token: {}} : undefined, data: {sessionId: id}, rawRequest: {}, acceptsStreaming: false,
});
const rejects = async (p, code) => { try { await p; } catch (e) { assert.equal(e.code, code, ...); return; } assert.fail(...); };
async function t(name, fn) { try { await fn(); results.push([name, true]); console.log('PASS', name); } catch ... }
```

### EMULATOR_TRIGGER_TEST
// SOURCE: functions/emulator-tests/trigger.test.mjs:12-24
```js
async function waitFor(fn, what, ms = 25000) { ... }
await t('public create: projection appears ...', async () => {
  await db.doc('liveSessions/a1').set(base());
  const p = await waitFor(() => pub('a1'), 'a1 projection');
```

### RULES_TEST
// SOURCE: functions/emulator-tests/rules.test.mjs:12-30, 52-60
```js
await env.withSecurityRulesDisabled(async (ctx) => { const d = ctx.firestore(); await setDoc(doc(d, 'groups/g1/members/owner1'), {role: 'owner'}); ... });
const as = (uid) => env.authenticatedContext(uid).firestore();
await t('guest cannot write publicEvents', () => assertFails(setDoc(doc(anon, 'publicEvents/x'), {a: 1})));
```
Seeded groups: `g1` (owner `owner1`, admin `admin1`), `g2` (owner `mallory`). `liveSessions/s1` is `groupId: 'g1'`, `eventDate` 1 h in the past.

### CALLABLE_FROM_CLIENT
// SOURCE: lib/services/session_service.dart:718-731
```dart
try {
  await FirebaseFunctions.instanceFor(region: 'southamerica-east1')
      .httpsCallable(name)
      .call({'sessionId': sessionId});
} on FirebaseFunctionsException catch (e) {
  throw callableError(e);
}
```

### SERVICE_QUERY_PATTERN
// SOURCE: lib/services/session_service.dart:124-134
```dart
final snapshot = await _firestore
    .collection('liveSessions')
    .where('groupId', isEqualTo: groupId)
    .where('eventDate', isGreaterThanOrEqualTo: Timestamp.now())
    .orderBy('eventDate')
    .get();
```
It maps each doc to a `SessionModel` from an explicit field list that excludes `players` (lines 138-160). `getPastSessions` needs the same mapping: extract it to a private helper used by both.

### STORAGE_UPLOAD_PATTERN
// SOURCE: lib/services/storage_service.dart:55-72
```dart
Future<String> uploadEventBanner(String ownerKey, XFile file) async {
  try {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final ref = _storage.ref().child('event_banners/$ownerKey/$ts.jpg');
    final bytes = await file.readAsBytes();
    final snapshot = await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return await snapshot.ref.getDownloadURL();
  } catch (e) {
    throw Exception('Failed to upload event banner: $e');
  }
}
```

### MODEL_PATTERN
// SOURCE: lib/models/group_model.dart:1-60
`toMap()` / `fromMap(Map)` / `fromDocument(DocumentSnapshot)`, `Timestamp` <-> `DateTime`, tolerant `?? ''` defaults.

### STATE_AND_FAKE_SERVICE_TEST
// SOURCE: test/group_events_cubit_test.dart:1-60
```dart
class _FakeSessions implements SessionService {
  ...
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
test('loads the events of the given groups', () async { ... });
```
Plain `flutter_test`; no `bloc_test`/`mocktail` dependency. Don't add one.

### CLIENT_POLICY_MIRROR
// SOURCE: lib/utils/manage_event.dart:1-12
A pure Dart function that "mirrors the server's `canManageEvent`" with a doc comment naming the server file; tested in a plain test.

### ROUTE_PATTERN
// SOURCE: lib/main.dart:259-286
```dart
GoRoute(path: 'info', name: 'group-info',
  builder: (context, state) { final id = state.pathParameters['id']!; return GroupInfoScreenLoader(groupId: id); }),
```
Sub-route of `group/:id`. Path helpers live in `lib/utils/app_paths.dart` (`groupPath`) and are tested in `test/app_paths_test.dart`.

### INDEX_FORMAT
// SOURCE: firestore.indexes.json (creditHistory entry)
```json
{"collectionGroup": "creditHistory", "queryScope": "COLLECTION",
 "fields": [{"fieldPath": "userId", "order": "ASCENDING"}, {"fieldPath": "createdAt", "order": "DESCENDING"}, {"fieldPath": "__name__", "order": "DESCENDING"}],
 "density": "SPARSE_ALL"}
```
`liveSessions` already has `groupId ASC, eventDate ASC, __name__ ASC` (works for `getPastSessions` with `orderBy('eventDate', descending: true)`).

### UI_RULES
// SOURCE: docs/DESIGN.md §1-3, CLAUDE.md
Imports are `package:material_ui/material_ui.dart` (not `flutter/material.dart`). Colors from `Theme.of(context)` / `AppColors`; headings with `headlineSmall` / `titleLarge`; `PlatformCachedImage` for network images; `Skeleton` while loading; no hard-coded `Colors.*`, no inline `TextStyle` colors (do not copy the `onPrimary` inline style in `group_detail_screen.dart`'s AppBar buttons). Product copy in Spanish.

---

## Files to Change

| File | Action | Justification |
|---|---|---|
| `functions/src/galleryPolicy.ts` | CREATE | pure functions: album id, cover choice, `canSetCover`, request validation |
| `functions/test/galleryPolicy.test.ts` | CREATE | unit tests for the above |
| `functions/src/gallery.ts` | CREATE | `syncAlbum` (exported core), trigger `onGalleryPhotoWritten`, callable `setAlbumCover` |
| `functions/src/index.ts` | UPDATE | export the two functions |
| `functions/emulator-tests/gallery.test.mjs` | CREATE | `syncAlbum` + `setAlbumCover` on the Firestore emulator |
| `functions/emulator-tests/trigger.test.mjs` | UPDATE | one trigger-through-emulator case for photos |
| `functions/emulator-tests/rules.test.mjs` | UPDATE | rules for `photos` and `albums` |
| `functions/package.json` | UPDATE | add `gallery.test.mjs` to `test:emulator` |
| `firestore.rules` | UPDATE | `photos` + `albums` under `groups/{groupId}` |
| `firestore.indexes.json` | UPDATE | `photos`: `eventId ASC, createdAt DESC, __name__ DESC` |
| `storage.rules` | CREATE | verbatim live rules + `group_gallery` |
| `firebase.json` | UPDATE | `"storage": {"rules": "storage.rules"}` |
| `lib/models/gallery_photo_model.dart` | CREATE | photo model |
| `lib/models/gallery_album_model.dart` | CREATE | album model + `kLooseAlbumId` |
| `lib/utils/gallery_permissions.dart` | CREATE | `canDeletePhoto`, `canSetCover` |
| `lib/utils/app_paths.dart` | UPDATE | `galleryPath(groupId, {albumId})` |
| `lib/services/storage_service.dart` | UPDATE | `uploadGalleryPhoto`, `deleteByPath` |
| `lib/services/session_service.dart` | UPDATE | `getPastSessions` + shared mapping helper |
| `lib/services/gallery_service.dart` | CREATE | Firestore + Storage + callable I/O |
| `lib/bloc/gallery/gallery_bloc.dart`, `gallery_event.dart`, `gallery_state.dart` | CREATE | BLoC |
| `lib/screens/group_gallery_screen.dart` | CREATE | gallery UI |
| `lib/widgets/gallery_photo_viewer.dart` | CREATE | full-screen viewer |
| `lib/widgets/gallery_upload_sheet.dart` | CREATE | pick photos + choose album |
| `lib/main.dart` | UPDATE | route `gallery` under `group/:id` |
| `lib/screens/group_detail_screen.dart` | UPDATE | "Galería" action |
| `test/gallery_permissions_test.dart`, `test/gallery_models_test.dart`, `test/gallery_bloc_test.dart` | CREATE | Dart tests |
| `test/app_paths_test.dart` | UPDATE | `galleryPath` cases |
| `docs/ARCHITECTURE.md`, `README.md`, `CLAUDE.md`, `AGENTS.md` | UPDATE | routes, data model, functions, deploy order |

## NOT Building
- Comments, likes, captions, tags, video; zip export; sharing outside the group.
- Editing, rotating, reordering, moving a photo between albums.
- Quotas, moderation queues, reporting; push notifications for new photos.
- Gallery cleanup when a whole group is deleted.
- Backfill of existing group images or event banners.
- A Storage-emulator rules test (the script runs Firestore/Functions emulators only); Storage rules are validated by the Firebase rules validator plus a manual checklist.
- Any change to `liveSessions` rules.

---

## Step-by-Step Tasks

## MILESTONE 1: Backend and rules (Tasks 1-5c)

### Task 1: Server policy (pure functions) + unit tests
- **ACTION**: Create `functions/src/galleryPolicy.ts` and `functions/test/galleryPolicy.test.ts`.
- **IMPLEMENT**:
  - `export const LOOSE_ALBUM = 'loose'`.
  - `albumIdOf(eventId: unknown): string` → `typeof eventId === 'string' && eventId ? eventId : LOOSE_ALBUM`.
  - `eventIdOf(albumId: string): string | null` → `albumId === LOOSE_ALBUM ? null : albumId`.
  - `canSetCover(role: unknown): boolean` → `role === 'owner' || role === 'admin'`.
  - `chooseCover(currentCoverId: string | null, currentCoverExists: boolean, newestId: string | null): string | null` → keep the current cover while its photo exists; else the newest remaining id; `null` when there is none.
  - `coverRequestError(...)`: returns `{code, message}` or null for: bad arguments (`invalid-argument`, "Datos inválidos."), caller not owner/admin (`permission-denied`, "Solo el dueño o un administrador puede cambiar la portada."), album missing (`not-found`, "No encontramos este álbum."), photo missing or in another album (`failed-precondition`, "Esa foto no pertenece a este álbum.").
- **MIRROR**: `TRIGGER_PATTERN` (pure function next to the trigger, tested with `node --test`), `FUNCTION_ERROR_COPY` (Spanish).
- **IMPORTS**: none (pure). Test: `import {test} from 'node:test'; import assert from 'node:assert/strict';`.
- **GOTCHA**: `eventId` is stored as an explicit `null` for loose photos; do not treat `undefined`/`''` differently.
- **VALIDATE**: `cd functions && npm test` passes, all new tests green.

### Task 2: `syncAlbum`, the trigger and `setAlbumCover`
- **ACTION**: Create `functions/src/gallery.ts`; export from `functions/src/index.ts`.
- **IMPLEMENT**:
  - `export async function syncAlbum(db: Firestore, groupId: string, albumId: string): Promise<void>`:
    1. `photos = db.collection('groups/'+groupId+'/photos')`; filtered = `photos.where('eventId', '==', eventIdOf(albumId))`.
    2. `count = (await filtered.count().get()).data().count`.
    3. `albumRef = db.doc('groups/'+groupId+'/albums/'+albumId)`. If `count === 0` → `albumRef.delete()` and return.
    4. Read `album = await albumRef.get()`. Newest = `filtered.orderBy('createdAt','desc').limit(1).get()`. Current cover exists = `album.get('coverPhotoId')` set and `photos.doc(thatId).get().exists`. `coverId = chooseCover(...)`; `coverUrl` = that photo doc's `url`.
    5. `albumRef.set({eventId, photoCount: count, coverPhotoId, coverUrl, updatedAt: FieldValue.serverTimestamp(), ...(album.exists ? {} : {title, eventDate})}, {merge: true})`. When creating: for an event album read `liveSessions/{albumId}` for `title` and `eventDate` (fallback title `'Evento'`, `eventDate: null`); for `loose`: title `'Sin evento'`, `eventDate: null`.
  - `export const onGalleryPhotoWritten = onDocumentWritten({document: 'groups/{groupId}/photos/{photoId}', region: 'southamerica-east1'}, ...)`: take `after ?? before` data, `albumId = albumIdOf(data.eventId)`, call `syncAlbum`. (Photos are immutable, so the album never changes between before and after.)
  - `export const setAlbumCover = onCall(async (request) => {...})`: auth check (`unauthenticated`, "Debes iniciar sesión."); read `groupId`, `albumId`, `photoId` with the `id()` helper; role from `groups/{groupId}/members/{uid}`; load album and photo; run `coverRequestError`; `albumRef.update({coverPhotoId, coverUrl: photo.url, updatedAt: serverTimestamp()})`; return `{}`.
  - `functions/src/index.ts`: `export {onGalleryPhotoWritten, setAlbumCover} from './gallery';`.
- **MIRROR**: `TRIGGER_PATTERN`, `CALLABLE_PATTERN`, `FUNCTION_ERROR_COPY`.
- **IMPORTS**: `onDocumentWritten` from `firebase-functions/v2/firestore`; `onCall, HttpsError` from `firebase-functions/v2/https`; `getFirestore, FieldValue, Firestore` from `firebase-admin/firestore`; policy from `./galleryPolicy`.
- **GOTCHA**: recompute from the source of truth (`count()`), never increment: triggers are at-least-once. `where('eventId','==',null)` matches only documents with an explicit `null`, which the rules guarantee (key required). A manual cover must survive later uploads: `chooseCover` keeps it while the photo exists. Deleting the last photo deletes the album doc (its manual cover goes with it).
- **VALIDATE**: `cd functions && npm run build && npm test`.

### Task 3: Server emulator tests
- **ACTION**: Create `functions/emulator-tests/gallery.test.mjs`; add one case to `trigger.test.mjs`; add the new file to the `test:emulator` script in `functions/package.json` (first emulator run, before `rules.test.mjs`).
- **IMPLEMENT** (`gallery.test.mjs`, `syncAlbum` imported from `FN + '/lib/gallery.js'`, `setAlbumCover.run(...)` as in `EMULATOR_CALLABLE_TEST`): first photo creates the album (title/date from `liveSessions`, the photo as cover, count 1); second upload → count 2, cover unchanged; running `syncAlbum` twice leaves count unchanged; deleting the cover photo moves the cover to the newest remaining; deleting the last photo deletes the album; missing event → title `'Evento'`; loose album → title `'Sin evento'`; `setAlbumCover`: owner OK, admin OK, plain member `permission-denied`, photo of another album `failed-precondition`, missing photo `failed-precondition`, unauthenticated `unauthenticated`; a manual cover survives a later `syncAlbum` after another upload. `trigger.test.mjs`: create `groups/g1/photos/p1` (`eventId: null`) and `waitFor` `groups/g1/albums/loose` with `photoCount === 1`.
- **MIRROR**: `EMULATOR_CALLABLE_TEST`, `EMULATOR_TRIGGER_TEST`.
- **IMPORTS**: as the existing emulator tests (`createRequire`, `req('firebase-admin/...')`, `initializeApp({projectId: 'demo-proplay'})`).
- **GOTCHA**: `trigger.test.mjs` runs in the separate `--only firestore,functions` emulator run; `gallery.test.mjs` runs in the first (Firestore-only) run, so it must call `syncAlbum` directly. Seed with `Timestamp` values, distinct `createdAt` per photo so "newest" is deterministic. Use group ids that do not collide with other tests in the same emulator run (`gal1`, ...).
- **VALIDATE**: `cd functions && npm run test:emulator` (needs Java).

### Task 4: Firestore rules, rules tests and index
- **ACTION**: Update `firestore.rules`, `functions/emulator-tests/rules.test.mjs`, `firestore.indexes.json`.
- **IMPLEMENT**: inside `match /groups/{groupId}` (next to `members`):
  ```
  match /photos/{photoId} {
    allow read: if isGroupMember(groupId);
    allow create: if isGroupMember(groupId)
      && request.resource.data.keys().hasOnly(['url','storagePath','uploadedBy','eventId','createdAt'])
      && request.resource.data.keys().hasAll(['url','storagePath','uploadedBy','eventId','createdAt'])
      && request.resource.data.uploadedBy == request.auth.uid
      && request.resource.data.createdAt == request.time
      && request.resource.data.url is string
      && request.resource.data.storagePath == 'group_gallery/' + groupId + '/' + photoId + '.jpg'
      && (request.resource.data.eventId == null || (
            request.resource.data.eventId is string
            && get(/databases/$(database)/documents/liveSessions/$(request.resource.data.eventId)).data.groupId == groupId
            && get(/databases/$(database)/documents/liveSessions/$(request.resource.data.eventId)).data.eventDate <= request.time));
    allow update: if false;
    allow delete: if isGroupMember(groupId)
      && (resource.data.uploadedBy == request.auth.uid || isGroupStaff(groupId));
  }
  match /albums/{albumId} {
    allow read: if isGroupMember(groupId);
    allow write: if false;
  }
  ```
  Rules tests (as in `RULES_TEST`; seed members, a started event of `g1`, a future event of `g1`, an event of `g2`): non-member cannot read photos or albums; member reads; member creates own loose photo and own photo in a started event of the group; cannot create with another `uploadedBy`, extra field, missing `eventId` key, wrong `storagePath`, an event of another group, a future event, a non-existent event, `createdAt` not `serverTimestamp`; nobody updates; uploader and owner/admin delete, another plain member cannot; nobody writes `albums`; the owner of `g2` cannot touch `g1`. Index: add the `photos` entry in `INDEX_FORMAT` (`eventId ASC, createdAt DESC, __name__ DESC`, `COLLECTION` scope).
- **MIRROR**: `RULES_TEST`; existing rule style in `firestore.rules` (comments explain intent).
- **IMPORTS**: none new in the rules; tests reuse the file's imports (`serverTimestamp` is already imported there).
- **GOTCHA**: never loosen existing rules; do not touch `liveSessions`. The `eventId` key must be present (null for loose) because the trigger queries `eventId == null`. `isGroupStaff` does `get()` on the caller's member doc and errors (denies) if it is missing, which is acceptable for a delete. Export the live indexes before editing (`npx -y firebase-tools@latest firestore:indexes`) and diff, as CLAUDE.md requires; never deploy rules without diffing against the console.
- **VALIDATE**: `cd functions && npm run test:emulator` (rules test), then the Firebase rules validator (MCP `firebase_validate_security_rules`, type `firestore`) on the file.

### Task 5: Storage rules and `firebase.json`
- **ACTION**: Create `storage.rules`; add the `storage` section to `firebase.json`.
- **IMPLEMENT**: re-fetch the live Storage rules (Firebase MCP `firebase_get_security_rules`, type `storage`; they had three paths: `profile_images/{fileName}`, `group_images/{fileName}`, `event_banners/{groupId}/{fileName}`, plus `signedIn()`, `isGroupStaff(groupId)` and `validImage()` at 5 MB). Write `storage.rules` as a verbatim copy plus:
  ```
  function isGroupMember(groupId) {
    return signedIn()
      && firestore.exists(/databases/(default)/documents/groups/$(groupId)/members/$(request.auth.uid));
  }
  // Gallery: members only. File name is {photoId}.jpg (the photo doc id).
  match /group_gallery/{groupId}/{fileName} {
    allow read: if isGroupMember(groupId);
    allow create: if isGroupMember(groupId) && validImage();
    allow delete: if isGroupStaff(groupId)
      || (isGroupMember(groupId)
          && firestore.get(/databases/(default)/documents/groups/$(groupId)/photos/$(fileName.split('\\.jpg')[0])).data.uploadedBy == request.auth.uid);
  }
  ```
  `firebase.json`: add `"storage": {"rules": "storage.rules"}` next to `firestore`.
- **MIRROR**: the live rules' own style (`fileName.split(...)` in `group_images`).
- **IMPORTS**: none.
- **GOTCHA**: deploying `storage.rules` replaces the console rules, so re-fetch and diff right before the first deploy; if the live rules changed, merge them first. `isGroupStaff` in the live file does `firestore.get` on the caller's member doc; keep it unchanged. A file whose photo doc was never created (failed second write) can only be deleted by owner/admin: accepted orphan. The 1600 px / quality 80 compression keeps files under 5 MB; the rule is the backstop.
- **VALIDATE**: Firebase rules validator (`firebase_validate_security_rules`, type `storage`) returns no errors. Manual checklist after deploy (Task 5c): non-member cannot read a gallery file via the SDK; member can upload; uploader can delete own file; plain member cannot delete someone else's; existing profile, group image and banner uploads still work.

### Task 5b: M1 documentation
- **ACTION**: Update `docs/ARCHITECTURE.md`, `README.md`, `CLAUDE.md`, `AGENTS.md` for the backend only (keep CLAUDE.md and AGENTS.md in sync).
- **IMPLEMENT**: ARCHITECTURE §7: new subsections `groups/{id}/photos` and `groups/{id}/albums` (fields, who writes, the `loose` id, `eventId` always present and null for loose); §8 Cloud Functions paragraph: `onGalleryPhotoWritten` (recomputes the album with `count()`) and `setAlbumCover`; testing paragraph: the new `gallery` emulator test. README deploy-order block: functions first, then Storage rules and indexes, then the diffed Firestore rules, then hosting. CLAUDE.md / AGENTS.md: collections tree (`photos`, `albums`), functions list, and a "do not regress" line: gallery counters and covers are server-written; `storage.rules` is now in git (diff against the console before deploy).
- **MIRROR**: existing wording and tables in those docs.
- **IMPORTS**: none.
- **GOTCHA**: docs are English. Verify every path and function name you write exists. Routes and the feature map row belong to M2 (Task 13), not here.
- **VALIDATE**: read the diff; `grep -n "gallery" docs/ARCHITECTURE.md CLAUDE.md AGENTS.md README.md`.

### Task 5c: M1 gate and deploy hand-off
- **ACTION**: Run the M1 gate, then give the user the deploy checklist. Do not deploy.
- **IMPLEMENT**: run `cd functions && npm install && npm run build && npm test && npm run test:emulator` and the rules validator for both rules files. Then hand the user, in order: (1) `npx -y firebase-tools@latest deploy --only functions`; (2) re-fetch the live Storage rules and diff them against `storage.rules`, then `deploy --only storage` and `deploy --only firestore:indexes`; (3) wait for the new index to build; (4) diff `firestore.rules` against the console, then `deploy --only firestore:rules`; (5) manual check that profile photo, group photo and event banner uploads still work. Open the M1 PR.
- **MIRROR**: `README.md` "Deploy order".
- **IMPORTS**: n/a.
- **GOTCHA**: do not start M2 before the user confirms the deploy. An upload before the trigger is live leaves an album without a summary doc (the next photo write fixes it).
- **VALIDATE**: all server tests green; the user confirms step 5.

## MILESTONE 2: App (Tasks 6-15)

Start from `main` after M1 is merged and deployed.

### Task 6: Dart models and permissions
- **ACTION**: Create `lib/models/gallery_photo_model.dart`, `lib/models/gallery_album_model.dart`, `lib/utils/gallery_permissions.dart`.
- **IMPLEMENT**:
  - `GalleryPhotoModel {id, url, storagePath, uploadedBy, eventId (String?), createdAt}` with `fromMap(String id, Map)`; `albumId` getter `eventId ?? kLooseAlbumId`. Creation writes are built by the service (it needs `FieldValue.serverTimestamp()`).
  - `GalleryAlbumModel {id, eventId?, title, eventDate (DateTime?), photoCount, coverPhotoId, coverUrl, updatedAt}` with `fromMap(String id, Map)`; `const kLooseAlbumId = 'loose'` in this file; `isLoose`.
  - `canDeletePhoto({required String uid, required String uploadedBy, required String? role}) => uploadedBy == uid || role == 'owner' || role == 'admin'`; `canSetCover(String? role) => role == 'owner' || role == 'admin'`; `sortAlbums(List<GalleryAlbumModel>)`: `loose` first, then newest `eventDate` first. Doc comments say they mirror `functions/src/galleryPolicy.ts` and `firestore.rules`.
- **MIRROR**: `MODEL_PATTERN`, `CLIENT_POLICY_MIRROR`.
- **IMPORTS**: `package:cloud_firestore/cloud_firestore.dart` (`Timestamp`).
- **GOTCHA**: keep `Timestamp` null-tolerant: a just-written photo seen from a local snapshot has a pending `createdAt` (null) until the server answers; fall back to `DateTime.now()`.
- **VALIDATE**: `flutter analyze` (expect only the known `include_file_not_found`); tests in Task 12.

### Task 7: `StorageService`, `SessionService.getPastSessions`, path helper
- **ACTION**: Update `lib/services/storage_service.dart`, `lib/services/session_service.dart`, `lib/utils/app_paths.dart`, `test/app_paths_test.dart`.
- **IMPLEMENT**:
  - `StorageService.uploadGalleryPhoto(String groupId, String photoId, XFile file)` → `ref('group_gallery/$groupId/$photoId.jpg').putData(bytes, SettableMetadata(contentType: 'image/jpeg'))`, returns the download URL (same shape as `uploadEventBanner`). `deleteByPath(String path)`: `_storage.ref().child(path).delete()`, treating `object-not-found` as success.
  - `SessionService.getPastSessions(String groupId)`: `where('groupId', isEqualTo: groupId).where('eventDate', isLessThan: Timestamp.now()).orderBy('eventDate', descending: true)`, same field mapping as `getUpcomingSessions`; extract the mapping into a private helper used by both and keep `getUpcomingSessions` behavior identical.
  - `galleryPath(String groupId, {String? albumId}) => albumId == null ? '/group/$groupId/gallery' : '/group/$groupId/gallery?album=$albumId'`; add tests to `test/app_paths_test.dart` (follow its existing style).
- **MIRROR**: `STORAGE_UPLOAD_PATTERN`, `SERVICE_QUERY_PATTERN`.
- **IMPORTS**: existing ones in those files.
- **GOTCHA**: the `groupId + eventDate` index already exists (descending order is served by the same index). Do not catch and swallow errors in the query (match the existing `rethrow`).
- **VALIDATE**: `flutter test test/app_paths_test.dart`; `flutter analyze`.

### Task 8: `GalleryService`
- **ACTION**: Create `lib/services/gallery_service.dart`.
- **IMPLEMENT**: constructor `GalleryService({FirebaseFirestore? firestore, StorageService? storage})`. Methods:
  - `Stream<List<GalleryAlbumModel>> streamAlbums(String groupId)` → `groups/{id}/albums` snapshots mapped with `fromMap`, then `sortAlbums`.
  - `Future<({List<GalleryPhotoModel> photos, bool hasMore})> getPhotos(String groupId, {String? albumId, GalleryPhotoModel? after, int limit = 60})` → `orderBy('createdAt', descending: true).orderBy(FieldPath.documentId, descending: true)`, filter `eventId == null` for `loose`, `eventId == X` for an event album, none for all; `startAfter([after.createdAt, after.id])`; fetch `limit + 1` to compute `hasMore`.
  - `Future<GalleryPhotoModel> uploadPhoto({groupId, XFile file, String? eventId, required String uid})` → new id `collection.doc().id`; `uploadGalleryPhoto`; then `doc(id).set({'url', 'storagePath', 'uploadedBy': uid, 'eventId': eventId, 'createdAt': FieldValue.serverTimestamp()})`. If the document write fails, call `deleteByPath` best-effort (it may be denied; ignore) and rethrow.
  - `Future<void> deletePhoto(GalleryPhotoModel photo, String groupId)` → `deleteByPath(photo.storagePath)` first, then `doc(photo.id).delete()`.
  - `Future<void> setAlbumCover({groupId, albumId, photoId})` → callable `setAlbumCover` as in `CALLABLE_FROM_CLIENT`, `callableError`.
- **MIRROR**: `SERVICE_QUERY_PATTERN`, `CALLABLE_FROM_CLIENT`, `STORAGE_UPLOAD_PATTERN`.
- **IMPORTS**: `cloud_firestore`, `cloud_functions`, `image_picker` (`XFile`), `package:proplay/utils/error_message.dart`, models, `StorageService`.
- **GOTCHA**: `eventId` must be written even when null. `createdAt` must be `FieldValue.serverTimestamp()` (the rule requires `== request.time`). The service is I/O only: no state, no `BuildContext`. Delete the file before the document so the Storage delete rule can still read the photo doc.
- **VALIDATE**: `flutter analyze`.

### Task 9: `GalleryBloc`
- **ACTION**: Create `lib/bloc/gallery/gallery_event.dart`, `gallery_state.dart`, `gallery_bloc.dart`.
- **IMPLEMENT**: events: `GalleryStarted(groupId, albumId?)` (subscribes to albums with `emit.forEach`, loads the first page and the caller's role via `GroupService.getMemberRole`), `GalleryLoadMore`, `GalleryUploadRequested(List<XFile> files, String? eventId)`, `GalleryPhotoDeleted(GalleryPhotoModel)`, `GalleryCoverSet(photoId, albumId)`, `GalleryErrorDismissed`. One `Equatable` `GalleryState`: `albums`, `photos`, `role`, `loading`, `loadingMore`, `hasMore`, `uploadDone`, `uploadTotal`, `error` (String?). Constructor takes `GalleryService`, `GroupService` and `currentUserId` (constructor-injected). Upload runs sequentially (one at a time), updates `uploadDone`, continues after a failed file and reports a single Spanish error at the end; on completion reloads the first page. Errors go through `userMessage`.
- **MIRROR**: `STATE_AND_FAKE_SERVICE_TEST` (state style of `GroupEventsState`), `lib/bloc/group_detail/group_detail_bloc.dart` (wiring).
- **IMPORTS**: `flutter_bloc`, `equatable`, models, services, `package:proplay/utils/error_message.dart`.
- **GOTCHA**: the album doc is written by the trigger a moment after the upload, so albums come from a stream (it updates itself), not from a reload. Do not call Firebase from widgets. Ignore a stale page response when the album filter changed (latest wins, as `GroupEventsCubit._seq` does).
- **VALIDATE**: tests in Task 12.

### Task 10: Upload sheet and photo viewer widgets
- **ACTION**: Create `lib/widgets/gallery_upload_sheet.dart` and `lib/widgets/gallery_photo_viewer.dart`.
- **IMPLEMENT**:
  - Upload sheet (modal bottom sheet, returns a record `({List<XFile> files, String? eventId})?`): "Elegir fotos" calls `ImagePicker().pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 80)`; dropdown "Álbum" with "Sin evento" plus the events from `SessionService.getPastSessions` passed in by the screen (the widget gets a list, no Firebase calls); preselect the current album; confirm button "Subir N fotos".
  - Viewer: `PageView` over the loaded photos starting at the tapped index, each page `InteractiveViewer` + `PlatformCachedImage` (`BoxFit.contain`); top bar with close; actions "Eliminar" (only when `canDeletePhoto`) with a confirmation dialog, and "Usar como portada" (only when `canSetCover`), the current cover marked. Callbacks `onDelete(photo)` / `onSetCover(photo)` only; the viewer dispatches nothing itself.
- **MIRROR**: `UI_RULES`; `PlatformCachedImage` usage in `lib/widgets/cached_image.dart`.
- **IMPORTS**: `package:material_ui/material_ui.dart`, `image_picker`, `package:proplay/widgets/cached_image.dart`, `package:proplay/utils/gallery_permissions.dart`.
- **GOTCHA**: no hard-coded colors; use `Theme.of(context)` / `AppColors`. The web has no file path: read bytes with `XFile.readAsBytes()`, never `dart:io` `File`. Keep delete behind a confirmation.
- **VALIDATE**: `flutter analyze`; widget behavior checked manually in the browser validation.

### Task 11: Gallery screen, route and entry point
- **ACTION**: Create `lib/screens/group_gallery_screen.dart`; update `lib/main.dart` and `lib/screens/group_detail_screen.dart`.
- **IMPLEMENT**:
  - `GroupGalleryScreen({groupId, albumId})` provides `GalleryBloc` (`BlocProvider(create: ... ..add(GalleryStarted(groupId, albumId)))`, as `GroupDetailScreen` does) and builds: chips "Todas / Álbumes / Sueltas" (when no album is open), the albums grid (cover via `PlatformCachedImage`, title with `titleMedium`, "N fotos", date with `intl`), the photos grid (columns by available width with `LayoutBuilder`: 2 / 3 / 4+), "Cargar más" at the end, `Skeleton` tiles while loading, an empty state ("Aún no hay fotos. ¡Sé el primero en subir una!"), upload progress ("Subiendo 3 de 8"), and a `BlocListener` that shows `state.error` in a `SnackBar` then dispatches `GalleryErrorDismissed`. Opening an album: `context.push(galleryPath(groupId, albumId: id))`. The "Subir fotos" button opens the upload sheet.
  - `lib/main.dart`: under `group/:id` routes add `GoRoute(path: 'gallery', name: 'group-gallery', builder: (context, state) => GroupGalleryScreen(groupId: state.pathParameters['id']!, albumId: state.uri.queryParameters['album']))` plus its import.
  - `group_detail_screen.dart`: a "Galería" `TextButton` before "Eventos" calling `context.push(galleryPath(group.id))` (use theme styling, not the inline `onPrimary` color).
- **MIRROR**: `ROUTE_PATTERN`, `UI_RULES`; `docs/DESIGN.md` §3 for column and width rules.
- **IMPORTS**: `go_router`, `flutter_bloc`, `intl`, `package:proplay/utils/app_paths.dart`, the bloc, widgets and models above.
- **GOTCHA**: this screen is a child route of `group/:id`, already inside the shell: the back button uses `context.canPop() ? context.pop() : context.go(groupPath(groupId))` like `GroupDetailScreen`. Members-only is enforced by rules; a non-member who opens the URL gets a denied read, so show the `userMessage` text for `permission-denied`. Loose photos use `album=loose`.
- **VALIDATE**: `flutter analyze`; `flutter run -d chrome` manual flow below.

### Task 12: Dart tests
- **ACTION**: Create `test/gallery_permissions_test.dart`, `test/gallery_models_test.dart`, `test/gallery_bloc_test.dart`.
- **IMPLEMENT**: permissions (uploader, owner, admin, plain member, null role; `canSetCover`; `sortAlbums` puts `loose` first then newest event); models (`fromMap` round trip, `albumId` of a loose photo is `'loose'`, null `eventDate`); bloc with `_FakeGalleryService implements GalleryService` (`noSuchMethod` forward like `_FakeSessions`) and `_FakeGroups implements GroupService`: first page load + role, load more appends and clears `hasMore`, album filter, upload of three files updates progress and reloads, one failing file reports a single Spanish error and continues, delete removes the photo, set cover calls the service, stale page ignored.
- **MIRROR**: `STATE_AND_FAKE_SERVICE_TEST`.
- **IMPORTS**: `flutter_test`, the code under test.
- **GOTCHA**: plain `flutter_test` only; `XFile` can be built with `XFile.fromData`.
- **VALIDATE**: `flutter test`.

### Task 13: M2 documentation
- **ACTION**: Update `docs/ARCHITECTURE.md`, `CLAUDE.md`, `AGENTS.md` for the app only (keep CLAUDE.md and AGENTS.md in sync). The data model, functions and deploy docs were done in Task 5b.
- **IMPLEMENT**: ARCHITECTURE §4 routing table row `/group/:id/gallery` (`group-gallery`, `GroupGalleryScreen`, `?album=`); ARCHITECTURE §5/§10 mentions of the new screen, widgets and bloc if those sections list them; CLAUDE.md / AGENTS.md: the routes list, a "Gallery" row in the feature map (`GalleryBloc` + `GalleryService`, upload by any member, delete own / owner-admin any, cover by owner-admin).
- **MIRROR**: existing wording and tables in those docs.
- **IMPORTS**: none.
- **GOTCHA**: docs are English, product copy Spanish. Verify every path and function name you write exists.
- **VALIDATE**: read the diff; `grep -n "gallery" docs/ARCHITECTURE.md CLAUDE.md AGENTS.md README.md`.

### Task 14: M2 validation pass
- **ACTION**: Run the M2 gate (Flutter analyze and tests, plus the full server suite as a regression check), fix failures, re-run.
- **IMPLEMENT**: nothing new.
- **MIRROR**: n/a.
- **IMPORTS**: n/a.
- **GOTCHA**: `flutter analyze` always reports `include_file_not_found` (known, see CLAUDE.md); anything else is yours.
- **VALIDATE**: see "Validation Commands".

### Task 15: M2 hand-off (manual, user-run)
- **ACTION**: Run the manual checklist against the deployed M1, open the M2 PR and give the user the deploy command; do not deploy.
- **IMPLEMENT**: `flutter build web && npx -y firebase-tools@latest deploy --only hosting` (and ship the mobile builds). Nothing else is deployed in M2.
- **MIRROR**: `README.md` "Deploy order".
- **IMPORTS**: n/a.
- **GOTCHA**: M1 must be live first; otherwise album queries fail on the missing index and uploads are denied by the missing rules.
- **VALIDATE**: the "Manual Validation" checklist below.

---

## Testing Strategy

### Unit Tests

| Test | Input | Expected Output | Edge Case? |
|---|---|---|---|
| `albumIdOf(null)` / `albumIdOf('e1')` | null, 'e1' | `'loose'`, `'e1'` | yes |
| `chooseCover` keeps a live cover | cover exists | same id | |
| `chooseCover` cover deleted | cover missing, newest 'p9' | `'p9'` | yes |
| `chooseCover` no photos | none | `null` | yes |
| `canSetCover` | owner / admin / member / undefined | true / true / false / false | |
| `coverRequestError` | photo of another album | `failed-precondition` | yes |
| `canDeletePhoto` | uploader / owner / admin / other member | true / true / true / false | |
| `sortAlbums` | loose + 3 dated | loose first, then newest | |
| Bloc: upload 3 files, 1 fails | | progress 3/3, one error, reload | yes |
| Bloc: stale page | filter changed mid-load | ignored | yes |

### Edge Cases Checklist
- [ ] Empty gallery (no photos, no albums)
- [ ] Group with one album and 60+ photos (pagination)
- [ ] Upload of a file over 5 MB (rule rejects; error shown)
- [ ] Non-member opens the URL (permission denied message)
- [ ] Concurrent uploads by two members (count converges)
- [ ] Delete the cover photo; delete the last photo of an album
- [ ] Event deleted (`cancelEvent`) after photos exist (album keeps its stored title)
- [ ] Network failure in the middle of a batch upload
- [ ] Web and mobile pickers

---

## Validation Commands

M1 gate: the TypeScript build, `npm test`, `npm run test:emulator` and the rules validator (Task 5c). M2 gate: `flutter analyze`, `flutter test` (Task 14) and the manual checklist (Task 15), plus the server suite as a regression check.

### Static Analysis
```bash
flutter analyze
(cd functions && npm run build)
```
EXPECT: only the known `include_file_not_found` from `flutter analyze`; zero TypeScript errors.

### Unit Tests
```bash
flutter test test/gallery_permissions_test.dart test/gallery_models_test.dart test/gallery_bloc_test.dart test/app_paths_test.dart
(cd functions && npm test)
```
EXPECT: all pass.

### Full Test Suite
```bash
flutter test
(cd functions && npm install && npm run build && npm test)
(cd functions && npm run test:emulator)
```
EXPECT: no regressions; emulator suite (needs Java) passes including `gallery.test.mjs`, the photo rules cases and the trigger case.

### Rules validation
Firebase MCP `firebase_validate_security_rules` for `firestore.rules` and `storage.rules`. EXPECT: no errors or warnings introduced.

### Browser Validation
```bash
flutter run -d chrome
```
EXPECT: gallery works as designed (see manual checklist).

### Manual Validation
- [ ] Group detail shows "Galería"; it opens `/group/:id/gallery`; back returns to the group.
- [ ] Upload 3 photos as loose: the "Sin evento" album appears with count 3 and a cover.
- [ ] Upload to a past event: a new album appears with the event title and date.
- [ ] Future events are not selectable in the upload sheet.
- [ ] Owner sets another photo as cover; the album card updates; a later upload keeps that cover.
- [ ] Uploader deletes own photo; cannot delete another member's; owner/admin can delete any.
- [ ] A user who is not a member cannot read photos or albums (rules) and cannot fetch a gallery file through the Storage SDK.
- [ ] Existing profile photo, group photo and event banner uploads still work after `storage.rules`.

---

## Acceptance Criteria
- [ ] All tasks completed
- [ ] All validation commands pass
- [ ] Tests written and passing (Dart, TypeScript unit, emulator, rules)
- [ ] No type errors, no new analyzer findings
- [ ] Matches the UX design
- [ ] Docs updated (`ARCHITECTURE`, `README`, `CLAUDE`, `AGENTS`)

## Completion Checklist
- [ ] Code follows discovered patterns (BLoC only, services I/O only, callables for server-owned writes)
- [ ] Error copy in Spanish via `userMessage` / `callableError`
- [ ] No hard-coded colors; theme tokens only
- [ ] No Firebase calls in widgets
- [ ] No loosening of existing rules; `liveSessions` untouched
- [ ] `eventId` always written (null for loose)
- [ ] No scope additions beyond the design
- [ ] Self-contained: no further codebase searching needed

## Risks
| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Deploying `storage.rules` overwrites console rules that changed after 2026-12-17 | Medium | High (breaks uploads) | Re-fetch live rules and diff right before deploy (Tasks 5, 5c) |
| `image_picker` ignores size/quality options on web, files exceed 5 MB | Medium | Medium (uploads rejected) | Verify on web in the browser validation; if needed, downscale bytes client-side or lower the picker limits |
| Trigger lag: album summary appears seconds after an upload | High | Low | Albums come from a live stream; UI shows the photos grid immediately |
| Two concurrent syncs write a stale count | Low | Low | Every photo write recomputes with `count()`; the next write fixes it (accepted in the design) |
| Orphan Storage file when the second write fails | Low | Low | Best-effort delete; owner/admin can delete; accepted in the design |
| Storage rules read cost (`firestore.get` per request) | Medium | Low | Members-only reads, modest volume; acceptable |
| Index not yet built when the app ships | Medium | Medium | M1 deploys the index; M2 starts only after the user confirms it is built |
| M2 started before M1 is live | Medium | Medium | Task 5c ends with a user confirmation; M2 is cut from `main` after M1 merges |
| `SessionService` mapping refactor changes `getUpcomingSessions` | Low | Medium | Extract without changing fields; manual check of the group events list |

## Notes
- Design decisions that are mine (from the spec): 5 MB cap via the existing `validImage()`, 1600 px / q80 compression, immutable photos, eventual consistency, no backfill, cover change by owner/admin only (flagged to the user when asking for approval).
- Photos are immutable: the trigger therefore never moves a photo between albums.
- Download URLs carry a token and work for anyone holding the URL; members get URLs only through members-only reads; deleting the file kills the URL (accepted).
- Confidence for single-pass implementation: 8/10. The least certain parts are web behavior of `pickMultiImage` options and Storage rules, which only a deploy-time check can fully confirm.
