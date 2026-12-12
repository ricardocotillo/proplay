import 'package:intl/intl.dart';

/// Check-in (ticket `used`) opens this long before the event starts and never
/// closes. Undo is always allowed. Keep in sync with `CHECK_IN_LEAD_MS`
/// (functions/src/checkInPolicy.ts) and `isValidValidationUpdate`
/// (firestore.rules). The server decides; this only drives the UI.
const kCheckInLead = Duration(minutes: 15);

DateTime checkInOpensAt(DateTime eventDate) => eventDate.subtract(kCheckInLead);

bool canCheckInNow(DateTime eventDate, DateTime now) =>
    !now.isBefore(checkInOpensAt(eventDate));

/// "La validación abre el 26 nov 2026, 7:45 PM (15 min antes del evento)."
String checkInClosedMessage(DateTime eventDate) =>
    'La validación abre el '
    '${DateFormat.yMMMd().add_jm().format(checkInOpensAt(eventDate))} '
    '(15 min antes del evento).';
