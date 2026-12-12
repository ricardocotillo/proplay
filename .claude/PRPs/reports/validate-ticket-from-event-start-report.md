# Report: validate ticket from event start

## Summary
Marking a ticket `used` (QR scan and roster `checkInPlayer`) is allowed only from `eventDate - 15 min`, no upper limit. Undo stays free. Enforced in rules, callable and UI.

## Tasks
1. `functions/src/checkInPolicy.ts` + `functions/test/checkInPolicy.test.ts`.
2. `organizer.ts` `checkInPlayer`: `present && !used` throws `failed-precondition` before the window; used no-op and undo untouched.
3. `firestore.rules` `isValidValidationUpdate`: `request.time >= resource.data.eventDate - duration.value(15, 'm')`.
4. `lib/utils/check_in_window.dart` (+ `checkInClosedMessage`) + `test/check_in_window_test.dart`.
5. `ticket_service.validateTicket` guard, bloc early guard (`ValidateTicketError` keeps ticket), screen banner replaces button.
6. Roster: `TogglePresence` already shows the callable message (`failed-precondition` is passed through by `callableError`); no code change. Optional button disabling not done.
7. Docs: ARCHITECTURE.md (460, 582), CLAUDE.md, AGENTS.md.

## Validation
- `flutter analyze`: only include_file_not_found plus 6 errors inside `functions/node_modules/firebase-tools/templates` (appear because `npm install` created node_modules; none in lib/ or test/).
- `flutter test`: pass (all).
- `functions`: `npm install && npm run build && npm test`: pass (69 tests).
- `npm run test:emulator`: pass (rules 177/177, organizer incl. new cases, all suites).

## Files changed
functions/src/checkInPolicy.ts (new), functions/src/organizer.ts, functions/test/checkInPolicy.test.ts (new), functions/emulator-tests/{organizer,rules}.test.mjs, firestore.rules, lib/utils/check_in_window.dart (new), lib/services/ticket_service.dart, lib/bloc/validate_ticket/validate_ticket_bloc.dart, lib/screens/validate_ticket_screen.dart, test/check_in_window_test.dart (new), test/validate_ticket_bloc_test.dart, docs/ARCHITECTURE.md, CLAUDE.md, AGENTS.md.

## Deviations
- Existing emulator organizer tests that mark present on a 48 h event now use an event 6 min away (`hoursAhead: 0.1`).
- Banner uses `AppColors.muted` / theme surface; the existing button keeps its pre-existing `Colors.green`.

## Issues / unverified
- Nothing deployed. Check no legacy ticket lacks `eventDate` before deploying rules (rule denies if missing). Banner is static (no timer). UI not run manually.
