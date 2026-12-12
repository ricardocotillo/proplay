# Plan: Validar ticket solo desde la hora del evento

## Summary
Staff can mark a ticket `used` (QR scan or roster check-in) only from 15 min before `eventDate`. No upper limit. Enforced in three places: Firestore rules (QR path, client write), callable `checkInPlayer` (roster path), and UI (clear message, button hidden). Server time is the authority.

## User Story
As event staff, I want ticket validation blocked until the event is about to start, so that nobody is marked present days early or by a stray scan.

## Problem → Solution
Today any organizer validates any time (`ticket_service.dart:65`, rules `isValidValidationUpdate`, `checkInPlayer` "any time") → validation opens at `eventDate − 15 min`, no end limit, undo stays free.

## Metadata
- **Complexity**: Medium
- **Source PRD**: N/A
- **Estimated Files**: 11 (3 new)

## Decisions (user-confirmed)
| Question | Answer |
|---|---|
| Opens | 15 min before `eventDate` |
| Closes | Never (no upper limit) |
| Roster `checkInPlayer` | Same rule |

Own call (flag in review): undo (`present:false`, used→valid) stays allowed any time, so organizers can fix mistakes. Only valid→used is gated. superUser is also gated.

## UX
### Before
Scan QR → "Marcar como usado" always enabled.
### After
Before window: ticket card shows banner `La validación abre el <fecha hora> (15 min antes del evento).`; button hidden. Roster "mark present" shows the same message as error. Inside window: unchanged.

| Touchpoint | Before | After |
|---|---|---|
| `ValidateTicketScreen` | button always | banner, no button before window |
| Roster toggle | always | error `Aún no se puede validar…` before window |
| Rules | no time check | `request.time >= eventDate − 15m` |

## Mandatory Reading
| Priority | File | Lines | Why |
|---|---|---|---|
| P0 | `lib/services/ticket_service.dart` | 65-90 | `validateTicket` transaction |
| P0 | `firestore.rules` | 364-405 | `isValidValidationUpdate`, ticket update rule |
| P0 | `functions/src/organizer.ts` | 258-300 | `checkInPlayer` |
| P0 | `lib/bloc/validate_ticket/validate_ticket_bloc.dart` | all | load + confirm flow, `ValidateTicketError` keeps ticket |
| P1 | `lib/screens/validate_ticket_screen.dart` | 195-235 | used banner + confirm button |
| P1 | `lib/models/ticket_model.dart` | 19, 58 | `eventDate` snapshot, `isUsed` |
| P1 | `functions/src/reminderPolicy.ts` + `functions/test/reminderPolicy.test.ts` | all | pure-policy-file pattern |
| P1 | `lib/bloc/session_detail/session_detail_bloc.dart` | ~270-290 | `TogglePresence` → `checkInPlayer` |
| P2 | `functions/emulator-tests/` (rules, organizer) | all | emulator test style |
| P2 | `test/validate_ticket_bloc_test.dart` | all | fakes via `noSuchMethod`; `_ticket()` uses `DateTime(2030)` |
| P2 | `docs/ARCHITECTURE.md` | 460, 582 | text to update ("allowed any time") |

## Patterns to Mirror
- **Policy**: pure function in `functions/src/<x>Policy.ts`, unit-tested in `functions/test/<x>Policy.test.ts` (`node --test` via tsx). Take `nowMs` as argument.
- **Server errors**: `throw new HttpsError('failed-precondition', '<mensaje en español>')` (organizer.ts).
- **Client rule mirror**: pure Dart helper in `lib/utils/` like `manage_event.dart` `canManageEvent` ("keep the two in sync").
- **Copy** Spanish; colors from `Theme`/`AppColors`, no `Colors.*` in new code.
- **BLoC**: `ValidateTicketError(msg, ticket:, isOwnerOrAdmin:)` keeps loaded ticket on screen.

## Files to Change
| File | Action | Why |
|---|---|---|
| `functions/src/checkInPolicy.ts` | CREATE | `CHECK_IN_LEAD_MS`, `checkInOpensAtMs`, `canCheckIn` |
| `functions/test/checkInPolicy.test.ts` | CREATE | boundaries |
| `functions/src/organizer.ts` | UPDATE | gate `present && !used` with session `eventDate` |
| `firestore.rules` | UPDATE | time check in `isValidValidationUpdate` |
| `lib/utils/check_in_window.dart` | CREATE | `kCheckInLead`, `checkInOpensAt`, `canCheckInNow` |
| `test/check_in_window_test.dart` | CREATE | boundaries |
| `lib/services/ticket_service.dart` | UPDATE | guard in transaction (clear error vs rules denial) |
| `lib/bloc/validate_ticket/validate_ticket_bloc.dart` | UPDATE | early guard in confirm |
| `lib/screens/validate_ticket_screen.dart` | UPDATE | banner, hide button before window |
| `functions/emulator-tests/*` | UPDATE | rules + checkInPlayer cases |
| `docs/ARCHITECTURE.md`, `CLAUDE.md`, `AGENTS.md` | UPDATE | document rule, drop "any time" |

## NOT Building
- Upper time limit.
- Per-event configurable lead time.
- Gating undo.
- A server callable for QR validation (rules suffice).
- Changes to `recordAttendance` / no-show logic.

## Step-by-Step Tasks

### 1. Server policy
- **ACTION**: create `checkInPolicy.ts` + test.
- **IMPLEMENT**: `export const CHECK_IN_LEAD_MS = 15 * 60 * 1000; export const checkInOpensAtMs = (eventDateMs: number) => eventDateMs - CHECK_IN_LEAD_MS; export const canCheckIn = (eventDateMs: number, nowMs: number) => nowMs >= checkInOpensAtMs(eventDateMs);`
- **MIRROR**: `reminderPolicy.ts`.
- **VALIDATE**: `cd functions && npm test`: at opens-at → true; 1 ms before → false; after event end → true.

### 2. `checkInPlayer`
- **ACTION**: in the transaction, branch `present && !used`: read the session `eventDate` (check what `loadSession` returns in `organizer.ts`; else `tx.get` the session) and throw `HttpsError('failed-precondition', 'Aún no se puede validar: la asistencia abre 15 min antes del evento.')` when `!canCheckIn(...)`.
- **GOTCHA**: `present && used` stays a silent no-op. Undo branch untouched.
- **VALIDATE**: emulator: before window → error; inside → ok; undo before window → ok.

### 3. Firestore rules
- **ACTION**: add `&& request.time >= resource.data.eventDate - duration.value(15, 'm')` to `isValidValidationUpdate`.
- **GOTCHA**: `resource.data.eventDate` is the ticket snapshot; event date is frozen once players joined, so it matches. Check no legacy ticket lacks `eventDate` before deploy. Deploy rules last (CLAUDE.md order); diff against console first.
- **VALIDATE**: emulator rules test: before denied, inside allowed, after allowed.

### 4. Dart helper
- **ACTION**: `lib/utils/check_in_window.dart`: `const kCheckInLead = Duration(minutes: 15); DateTime checkInOpensAt(DateTime eventDate) => eventDate.subtract(kCheckInLead); bool canCheckInNow(DateTime eventDate, DateTime now) => !now.isBefore(checkInOpensAt(eventDate));` Comment pointing to the TS policy and the rules.
- **GOTCHA**: device clock may be wrong; client check is UX only.
- **VALIDATE**: `flutter test test/check_in_window_test.dart`.

### 5. Service, BLoC, screen
- **ACTION**: `validateTicket` throws `Exception('La validación abre a las HH:mm')` when `!canCheckInNow(ticket.eventDate, DateTime.now())` (after `isUsed` check). BLoC `_onConfirmValidateTicket`: same early guard emitting `ValidateTicketError(msg, ticket:, isOwnerOrAdmin: true)`. Screen: in the `else if (isOwnerOrAdmin)` branch show an info banner with `DateFormat.yMMMd().add_jm().format(checkInOpensAt(ticket.eventDate))` instead of the button when the window is closed.
- **GOTCHA**: rules denial arrives as `permission-denied` `FirebaseException` with an ugly message; pre-check avoids it. Banner is static (no timer): re-scan/reload.
- **VALIDATE**: bloc test with a past-date ticket variant → success; future (`DateTime(2030)`) → error, service not called.

### 6. Roster toggle
- **ACTION**: confirm `TogglePresence` error path (session_detail_bloc.dart ~276) shows the callable message; optionally disable "mark present" with `canCheckInNow`.
- **VALIDATE**: existing `session_detail_*` tests pass.

### 7. Docs
- **ACTION**: update `docs/ARCHITECTURE.md` (~460, ~582), and the `checkInPlayer`/ticket sentences in `CLAUDE.md` and `AGENTS.md` (keep in sync).

## Testing Strategy
| Test | Input | Expected | Edge |
|---|---|---|---|
| policy | now = start−15m | allowed | yes |
| policy | now = start−15m−1ms | denied | yes |
| policy | now after end | allowed | yes |
| rules | staff valid→used before window | denied | |
| rules | same inside window | allowed | |
| checkInPlayer | present before window | `failed-precondition` | |
| checkInPlayer | present, already used, before window | no-op | yes |
| checkInPlayer | present:false before window | ok | yes |
| bloc | confirm before window | Error with ticket, no service call | |

## Validation Commands
```bash
flutter analyze            # include_file_not_found is known/expected
flutter test
(cd functions && npm run build && npm test)
(cd functions && npm run test:emulator)   # needs Java
```
Manual: event starting in 2 h → scan shows banner; event starting in 10 min → button works.

## Acceptance Criteria
- [ ] QR validation blocked before start−15m (UI, service, rules).
- [ ] Roster mark-present blocked before start−15m; undo free.
- [ ] No upper limit.
- [ ] Tests pass; docs updated.

## Risks
| Risk | L | I | Mitigation |
|---|---|---|---|
| Old mobile build hits rules denial | Med | Low | Rules deploy last; only message is ugly |
| Clock skew | Low | Med | Server time decides; client is UX |
| Early arrivals >15 min | Med | Low | One constant in three places; change together |
| Legacy ticket without `eventDate` | Low | Med | Check data before rules deploy |

## Notes
- Three values must match: `kCheckInLead` (Dart), `CHECK_IN_LEAD_MS` (TS), `duration.value(15,'m')` (rules).
- `forgiveOnScan` trigger reacts to `used` writes; unaffected.
