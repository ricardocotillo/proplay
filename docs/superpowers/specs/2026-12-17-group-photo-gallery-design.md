# Group photo gallery — design

Date: 2026-12-17. Status: draft for approval.

## Intent

Members of a group want a place inside the group to look at photos and remember past events. Photos either belong to an event (an album per event) or are loose group photos. Only group members see them.

## Goals

- A gallery per group with three views: all photos, one album per past event, loose photos (no event).
- Any member can upload photos (several at once), to an event album or as loose photos.
- Members-only is enforced by security rules (Firestore and Storage), not just by hiding the screen.
- Full-screen viewer with swipe between photos.
- Works on web and mobile (the app is Flutter, web is the main surface).

## Non-goals

- Comments, likes, captions, tags, face recognition, video.
- Download-all / zip export, sharing outside the group, public albums.
- Photo editing, rotation, reordering. Photos are immutable once created (only deleted).
- Quotas per group, moderation queues, reporting.
- Moving a photo between albums after upload.
- Push notifications for new photos.
- Cleanup of gallery files when a whole group is deleted (groups are not deleted from the client in practice; revisit if that changes).

## Anti-goals

- No weakening of existing rules. `liveSessions` stays server-written for money and seats; the gallery must not require opening it to clients.
- No Firebase calls in widgets (BLoC rule in CLAUDE.md).
- Not a second image pipeline: reuse `StorageService` conventions (bytes upload, JPEG, compress before upload).

## Decisions made with the owner

- Visibility: group members only.
- Structure: event albums plus loose photos.
- Who uploads: any member. Who deletes: the uploader deletes their own; group owner and admin delete any.
- Approach A (below).

## Approaches considered

- **A. `groups/{id}/photos` collection, optional `eventId` (chosen).** One place for all photos; album = filter by `eventId`; loose = `eventId == null`. Rules lean on `members/`. Storage rules read Firestore with `firestore.get`. Trade-off: an upload can leave a file without a document if the second write fails; harmless and accepted.
- B. Photos as a subcollection of each `liveSessions` doc plus a separate collection for loose photos. Rejected: "all photos" needs two sources, and it needs client writes under `liveSessions`, which the rules protect.
- C. Storage only, folders per event. Rejected: no ordering, no uploader, rules cannot let each person delete only their own.

## Design

### Data

`groups/{groupId}/photos/{photoId}` (photoId = Firestore auto id, also the Storage file name):

```
url:         string   download URL
storagePath: string   group_gallery/{groupId}/{photoId}.jpg
uploadedBy:  string   uid
eventId:     string?  liveSessions id of an event of this group, or null (loose)
createdAt:   timestamp (server)
```

Model `GalleryPhotoModel` (`lib/models/gallery_photo_model.dart`) with `toMap`/`fromMap`; document it in `docs/ARCHITECTURE.md` section 7.

`groups/{groupId}/albums/{albumId}` — server-written summary per album. `albumId` = the event id for an event album, or the fixed id `loose` for the loose photos (event ids are Firestore auto ids, so no collision):

```
eventId:      string?  null for `loose`
title:        string   event title (denormalized at creation), "Sin evento" for `loose`
eventDate:    timestamp? event date (denormalized), null for `loose`
photoCount:   number   photos currently in the album
coverPhotoId: string   a photo of this album
coverUrl:     string   its url (so the album grid needs no photo reads)
updatedAt:    timestamp
```

Model `GalleryAlbumModel`. The album list is one query on `albums` (newest event first, `loose` pinned first); no `liveSessions` query from the client. An album doc exists only while `photoCount > 0`. "Todas" reads `photos` directly.

Who maintains it (server only, same philosophy as credits and seats: clients never write counters or covers):
- Firestore trigger `onGalleryPhotoWritten` on `groups/{g}/photos/{p}` (create and delete). It recomputes the album from the source of truth, so a retried delivery cannot double count: `photoCount` = `count()` aggregation of photos with that `eventId`; if 0, delete the album doc; else upsert it. The first time, it reads `liveSessions/{eventId}` for `title` and `eventDate` (fallback title "Evento" if the event is gone). Cover rule: keep the current cover while its photo exists; when there is none, or the cover photo was deleted, use the newest remaining photo.
- Callable `setAlbumCover({groupId, albumId, photoId})` (region `southamerica-east1`): caller must be group owner/admin, and the photo must exist and belong to that album; sets `coverPhotoId` and `coverUrl`. A manual choice survives later uploads and only changes if that photo is deleted.

### Rules (the privacy guarantee)

Firestore, `groups/{groupId}/photos/{photoId}`:
- read: `isGroupMember(groupId)`.
- create: `isGroupMember(groupId)`, `uploadedBy == request.auth.uid`, `createdAt == request.time`, keys exactly the five above, and `eventId` is null or the `liveSessions/{eventId}` doc has `groupId == groupId` and an `eventDate` that is not in the future (the event already started; the server enforces it, the client only filters the picker).
- update: never.
- delete: `uploadedBy == request.auth.uid` or `isGroupStaff(groupId)`.

Firestore, `groups/{groupId}/albums/{albumId}`:
- read: `isGroupMember(groupId)`.
- create, update, delete: never from clients (the trigger and `setAlbumCover` use the admin SDK).

Storage, `group_gallery/{groupId}/{fileName}` (new `storage.rules`):
- read: member of the group (via `firestore.get` of `groups/{groupId}/members/{uid}`).
- create: member and the existing `validImage()` (image content type, under 5 MB, same helper as the other paths; 1600 px / quality 80 compression keeps photos well under it).
- delete: member who is the `uploadedBy` of `groups/{groupId}/photos/{fileName-without-extension}`, or owner/admin. Client deletes the file first, then the document.
- no update.

Known limit, accepted: download URLs carry a token and work for anyone holding the URL. Members get URLs only through the members-only document read; deleting the file kills the URL.

The repo has no `storage.rules` and `firebase.json` has no `storage` section. The live Storage rules (fetched 2026-12-17 with the Firebase MCP `firebase_get_security_rules`, type `storage`) hold three paths: `profile_images/{fileName}`, `group_images/{fileName}`, `event_banners/{groupId}/{fileName}`, plus helpers `signedIn()`, `isGroupStaff(groupId)` (reads `members/` through `firestore.get`) and `validImage()`. Plan: create `storage.rules` as a verbatim copy of those live rules plus the new `group_gallery` match, and add `"storage": {"rules": "storage.rules"}` to `firebase.json`. Deploying then replaces the console rules, so the builder re-fetches the live rules right before the first deploy and diffs them against the file; never deploy without that diff, same discipline as `firestore.rules`.

### Client

Per CLAUDE.md architecture:
- `lib/services/gallery_service.dart`: stream/page photos of a group, read albums, upload (bytes), delete (file then doc), `setAlbumCover` (calls the callable). `StorageService` gets a `uploadGalleryPhoto(groupId, photoId, XFile)` in the style of `uploadEventBanner`.
- `lib/bloc/gallery/`: `GalleryBloc` with events load (albums + photos), load more, upload (list of files + optional eventId), delete, set cover; `Equatable` states with progress per upload and errors in Spanish.
- `lib/screens/group_gallery_screen.dart` (+ `_loader` if the group is needed first), route `/group/:id/gallery` inside the shell; album opened as `/group/:id/gallery?event=<id>` (or a sub-route; builder's call). Add the route to the routing table in `docs/ARCHITECTURE.md`.
- Entry point: a "Galería" action in the group detail AppBar next to "Eventos".
- Screen: tabs or chips "Todas / Álbumes / Sueltas"; grid of thumbnails; "Subir fotos" button (multi-select with `pickMultiImage`); inside an album the upload defaults to that album; elsewhere the user picks the event or "Sin evento". The picker lists the group's started events from a new `SessionService.getPastSessions(groupId)` (`groupId == X`, `eventDate < now`, newest first; the inverse of `getUpcomingSessions`; members already read their group's `liveSessions` under the current rules, so no rule change; check `firestore.indexes.json` for the `groupId + eventDate` index). Full-screen viewer: `PageView` + `InteractiveViewer`, delete action shown only when allowed. Album cards show cover, title and photo count (from the album doc). Owner/admin see "Usar como portada" in the viewer of a photo that belongs to an album (also for the loose photos); the current cover is marked.
- Look: follow `docs/DESIGN.md` (theme colors, display font headings, `CachedImage`, a skeleton while loading). No hard-coded colors.
- Compress before upload: `pickMultiImage(maxWidth: 1600, imageQuality: 80)`, upload as `image/jpeg`.
- Pagination: newest first, 60 per page, `startAfter` cursor, "load more" on scroll. Albums are not paginated (one query on `albums`); inside an album, photos are queried by `eventId` (`null` for loose) with the same paging.
- Needs a composite index `photos`: `eventId ASC, createdAt DESC` if the album view queries by event; add it to `firestore.indexes.json` (it mirrors the live indexes; export first).
- All user-facing copy in Spanish.

### Tests

- Pure functions: permission helpers (`canDeletePhoto(uid, photo, role)`, `canSetCover(role)`), album ordering (`loose` first, then newest event).
- Bloc test with a fake service (load, upload, delete, set cover, error).
- Functions tests (Firestore emulator, like the other triggers): first photo creates the album with title/date from the event and itself as cover; later uploads raise `photoCount` and keep the cover; a repeated delivery of the same event leaves the count unchanged; deleting the cover photo moves the cover to the newest remaining; deleting the last photo deletes the album; missing event falls back to "Evento"; `setAlbumCover` accepts owner/admin, rejects a plain member, a photo of another album and a missing photo.
- Rules tests in the existing emulator suite (`functions` `test:emulator`): albums are readable by members and writable by nobody from a client; non-member cannot read or create photos; member can create own; cannot create for another user, with a foreign event, or with extra fields; uploader and staff can delete; other member cannot. Storage rules test only if the emulator setup supports it cheaply.

## Calls made by me (check these)

- Storage rules reuse the existing 5 MB `validImage()` cap; 1600 px / quality 80 compression.
- Eventual consistency for `photoCount` and cover: every photo write recomputes the album, so a race between two writes is corrected by the next one; no transaction around the recompute. A `setAlbumCover` racing with the delete of that very photo is accepted.
- No backfill: existing group images and event banners do not enter the gallery.
- Photos are immutable (no update, no re-assign to another album).
- Album docs, counter and cover are server-maintained (trigger recomputes with `count()` so retries are safe), not client-written.
- Cover can be changed by group owner/admin only, not by any member (a shared presentation choice). Say so if you want any member, or the uploader of that photo, to be able to.
- The loose photos are a pseudo-album with id `loose` and get a cover and counter like the others.
- Album title and date are copied from the event when the album is created and not refreshed (a past event's date is frozen once players joined).
- Only events that already started can be chosen as an album when uploading.
- 60 photos per page.
- Docs in English, product copy in Spanish.

## Left to the builder

- Route shape for an album, tabs vs chips, grid sizing and skeleton details.
- Exact `StorageService` method signature and error mapping (`error_message.dart`).
- How to fetch the live Storage rules and merge them; whether to add a Storage emulator test.
- Whether upload runs sequentially or with limited concurrency; per-file progress UI.
- Deploy notes for the README. Order: functions (trigger + `setAlbumCover`) first, then Storage and Firestore rules and the index, then hosting; an upload before the trigger is live would leave an album without a doc. Document the new functions in `docs/ARCHITECTURE.md` and keep `CLAUDE.md` / `AGENTS.md` in sync (functions list, collections, routes).
