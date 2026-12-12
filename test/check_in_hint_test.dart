import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:proplay/widgets/check_in_hint.dart';

void main() {
  final event = DateTime(2026, 11, 26, 20);

  Widget host(DateTime Function() now) => MaterialApp(
    home: Scaffold(
      body: CheckInHint(eventDate: event, now: now),
    ),
  );

  testWidgets('shows the hint before the window and hides it when it opens', (
    tester,
  ) async {
    var now = event.subtract(const Duration(minutes: 15, seconds: 5));
    await tester.pumpWidget(host(() => now));
    expect(find.textContaining('La validación abre el'), findsOneWidget);

    now = now.add(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 6));
    expect(find.textContaining('La validación abre el'), findsNothing);
  });

  testWidgets('shows nothing once the window is open', (tester) async {
    await tester.pumpWidget(host(() => event));
    expect(find.textContaining('La validación abre el'), findsNothing);
  });
}
