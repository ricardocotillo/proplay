import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:proplay/widgets/share_event_button.dart';

Future<void> _openSheet(WidgetTester tester, [TargetPlatform? p]) async {
  debugDefaultTargetPlatformOverride = p;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          actions: const [ShareEventButton(eventId: 'abc', title: 'Pichanga')],
        ),
      ),
    ),
  );
  await tester.tap(find.byIcon(Icons.share_outlined));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sheet lists whatsapp, facebook and copy link', (tester) async {
    await _openSheet(tester);
    expect(find.text('Compartir por WhatsApp'), findsOneWidget);
    expect(find.text('Compartir en Facebook'), findsOneWidget);
    expect(find.text('Copiar enlace'), findsOneWidget);
  });

  for (final p in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('más opciones shows on $p', (tester) async {
      await _openSheet(tester, p);
      expect(find.text('Más opciones…'), findsOneWidget);
    });
  }

  testWidgets('más opciones is hidden on desktop', (tester) async {
    await _openSheet(tester, TargetPlatform.linux);
    expect(find.text('Más opciones…'), findsNothing);
  });

  testWidgets('tiles are ordered whatsapp, facebook, más opciones, copiar', (
    tester,
  ) async {
    await _openSheet(tester, TargetPlatform.android);
    final ys = [
      'Compartir por WhatsApp',
      'Compartir en Facebook',
      'Más opciones…',
      'Copiar enlace',
    ].map((t) => tester.getTopLeft(find.text(t)).dy).toList();
    expect(ys, [...ys]..sort());
  });
}
