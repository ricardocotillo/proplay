# Open events (events without a group) — design

Status: draft for approval. Size: small-to-medium change (one flow, one rules branch, one entry point).

## Intent and why

Creating an event today takes four steps: create a group, enter it, open its events, create the event. A new user does not know a group is required, so organizers never start. We want a verified organizer to open the app and create an event at once, with no group. Two goals: attract new organizers, and make casual events between friends easy.

## Goals

- A `superUser` can create an **open event**: no group, always public.
- A `superUser` can still create an event inside a group they own or administer (unchanged).
- A visible "Crear evento" entry point on the top level (Explorar / Mis partidos), for `superUser` only.
- The "who may create" rule lives in one place per side (`canCreateEvent` on the client, one rules function on the server) so opening it to every user later is a small edit.

## Non-goals

- Opening creation to non-`superUser` users (planned later, separate change).
- Free-only events for unverified users, price caps (decided for later, not now).
- Changing groups, membership, or how organizers get paid.

## Anti-goals

- No hidden "personal group" per organizer.
- No weakening of server-only money and seat rules. Open events use the same `joinSession`, `cancelParticipation`, `cancelEvent`, `removePlayer`, `checkInPlayer` paths.
- An open event must never end up private, and never visible only to a group.

## Constraints

- `groupId == ''` is the marker of an open event. The server code already tolerates it in `joinSession`, `cancelParticipation`, `organizer.ts`, `waitlist.ts`, `publicEvents.ts` (`if (data.groupId)`).
- Storage rules are not in git (console-managed, signed-in writes to `event_banners/**`). No Storage rules change is needed if the new path stays under `event_banners/`.
- Never loosen the rules that keep money and seats server-only.

## Approaches considered

1. **Same flow with an empty `groupId` (picked).** Template and live session are created as today with `groupId: ''`. Keeps recurrence, banner and the whole form. Needs one new rules branch.
2. Event without template (only `liveSessions`). Simpler data, but a second creation path and no weekly repeat.
3. Hidden personal group per organizer. No rules change, but pollutes groups and membership, and shows a false group name publicly.

Picked 1: smallest change, reuses almost everything, and the "open to everyone" step later is only a gate change.

## Design

**Data.** Open event: `sessionTemplates` and `liveSessions` with `groupId: ''`, `isPrivate: false`, `creatorId: uid`. `publicEvents` projection already works (no `groupName` when `groupId` is empty); the UI must handle a missing `groupName`.

**Firestore rules.**
- `sessionTemplates` create: add a branch `isSuperUser() && groupId == '' && isPrivate == false && creatorId == uid`. Update/delete for open templates: the creator who is `superUser`. Read of an open template: the creator.
- `liveSessions` create: same branch, plus the existing checks (empty seats, `validMax`, `validMin`).
- `liveSessions` update: add the creator branch for `groupId == ''` (today only `isGroupOwner`). `groupId`, `creatorId`, `players`, `playerCount` stay immutable; `isPrivate` must stay `false` for open events.
- One helper (for example `canCreateEventDoc(groupId)`) holds the creator gate, so opening it later is one edit.
- Add tests to `functions/emulator-tests` rules suite: open create allowed for superUser; denied for normal user; denied with `isPrivate: true`; denied with someone else's `creatorId`; update cannot set `groupId`.

**Client.**
- Route `/create-event` (no group) → `CreateSessionScreen(groupId: '')`. `createEventPath` accepts an empty group and returns `/create-event`. Keep `/group/:id/create-event`.
- `CreateSessionScreen`: when `groupId.isEmpty`, skip `_loadGroup`, set `_allowed = superUser`, hide the private switch (force `isPrivate: false`), show no group name, and after success go back to the feed instead of `groupPath`.
- `canCreateEvent`: add the open case (`superUser` only) next to the group case; one function, one gate.
- `StorageService.uploadEventBanner`: for an open event upload to `event_banners/open/{uid}/{ts}.jpg`.
- Entry point: a "Crear evento" action in Explorar and Mis partidos for `superUser` (placement is my call; the builder may adjust to the shell design in docs/DESIGN.md).
- Event screen and cards: tolerate an empty `groupId` / missing group name (show the organizer or nothing; builder decides).
- `SessionDetailBloc` / group-related reads that assume a group must skip when `groupId` is empty.

**Docs.** Update `docs/ARCHITECTURE.md` (routes table, §7 data model: open event marker) and the "Routing" and "Adding work" notes in `CLAUDE.md` / `AGENTS.md` (keep in sync).

## Left to the builder

- Exact label and placement of the entry point.
- What to show as the "organizer" line when there is no group name.
- Whether `recurringEvents` (admin import script) needs an open-event option: assumed no.
- Verify every client read of `groupId` (grep list: `session_detail_bloc`, `validate_ticket_bloc`, `session_bloc`, `ticket_model`, `credit_history_model`) tolerates `''`.

## Deploy note

Order as in the README: functions (none expected here) → hosting → rules. Rules change is additive, so old mobile builds keep working.
