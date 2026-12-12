import 'package:flutter_test/flutter_test.dart';
import 'package:proplay/utils/check_in_window.dart';

void main() {
  final event = DateTime(2026, 11, 26, 20);

  test('opens exactly 15 min before the start', () {
    expect(kCheckInLead, const Duration(minutes: 15)); // literal on purpose
    final opens = DateTime(2026, 11, 26, 19, 45);
    expect(checkInOpensAt(event), opens);
    expect(canCheckInNow(event, opens), isTrue);
    expect(
      canCheckInNow(event, opens.subtract(const Duration(milliseconds: 1))),
      isFalse,
    );
  });

  test('has no upper limit', () {
    expect(canCheckInNow(event, event), isTrue);
    expect(canCheckInNow(event, event.add(const Duration(days: 30))), isTrue);
  });
}
