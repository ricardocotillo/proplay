/**
 * Check-in (ticket `used`) opens this long before the event starts and never
 * closes. Keep in sync with `kCheckInLead` (lib/utils/check_in_window.dart) and
 * `duration.value(15, 'm')` in `isValidValidationUpdate` (firestore.rules).
 */
export const CHECK_IN_LEAD_MS = 15 * 60 * 1000;

export const checkInOpensAtMs = (eventDateMs: number): number => eventDateMs - CHECK_IN_LEAD_MS;

export const canCheckIn = (eventDateMs: number, nowMs: number): boolean =>
  nowMs >= checkInOpensAtMs(eventDateMs);
