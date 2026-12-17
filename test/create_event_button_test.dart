import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:proplay/bloc/auth/auth_bloc.dart';
import 'package:proplay/bloc/auth/auth_state.dart';
import 'package:proplay/models/user_model.dart';
import 'package:proplay/widgets/create_event_button.dart';
import 'package:proplay/widgets/organizer_cta_card.dart';

class _FakeUser extends Fake implements User {
  @override
  String get uid => 'u1';
}

/// Only what `context.watchUser` / `BlocProvider.value` read.
class _FakeAuthBloc extends Fake implements AuthBloc {
  _FakeAuthBloc(this._state);

  final AuthState _state;

  @override
  AuthState get state => _state;

  @override
  Stream<AuthState> get stream => const Stream.empty();

  @override
  Future<void> close() async {}
}

AuthState _signedIn({required bool superUser}) => AuthAuthenticated(
  firebaseUser: _FakeUser(),
  userModel: UserModel(
    uid: 'u1',
    email: 'a@b.pe',
    firstName: 'Ana',
    lastName: 'Perez',
    createdAt: DateTime(2026),
    documentType: 'dni',
    documentNumber: '12345678',
    superUser: superUser,
  ),
);

Future<void> _pump(
  WidgetTester tester,
  AuthState state, {
  Widget child = const CreateEventButton(),
}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: BlocProvider<AuthBloc>.value(
            value: _FakeAuthBloc(state),
            child: child,
          ),
        ),
      ),
      GoRoute(path: '/create-event', builder: (_, _) => const Text('form')),
      GoRoute(path: '/groups', builder: (_, _) => const Text('groups')),
    ],
  );
  return tester.pumpWidget(MaterialApp.router(routerConfig: router));
}

void main() {
  testWidgets('a superUser sees the create-event button', (tester) async {
    await _pump(tester, _signedIn(superUser: true));
    expect(find.text('Crear evento'), findsOneWidget);
  });

  testWidgets('a normal user does not', (tester) async {
    await _pump(tester, _signedIn(superUser: false));
    expect(find.text('Crear evento'), findsNothing);
  });

  testWidgets('a guest does not', (tester) async {
    await _pump(tester, AuthInitial());
    expect(find.text('Crear evento'), findsNothing);
  });

  testWidgets('"Evento abierto" opens the form without a group', (
    tester,
  ) async {
    await _pump(tester, _signedIn(superUser: true));
    await tester.tap(find.text('Crear evento'));
    await tester.pumpAndSettle();
    expect(find.text('En uno de mis grupos'), findsOneWidget);
    await tester.tap(find.text('Evento abierto'));
    await tester.pumpAndSettle();
    expect(find.text('form'), findsOneWidget);
  });

  testWidgets('the fab variant is a floating button for a superUser only', (
    tester,
  ) async {
    const fab = CreateEventButton(fab: true);
    await _pump(tester, _signedIn(superUser: true), child: fab);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await _pump(tester, _signedIn(superUser: false), child: fab);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('the organizer card shows for a superUser only', (tester) async {
    const card = OrganizerCtaCard();
    await _pump(tester, _signedIn(superUser: false), child: card);
    expect(find.text('¿Organizas partidos?'), findsNothing);
    await _pump(tester, _signedIn(superUser: true), child: card);
    expect(find.text('¿Organizas partidos?'), findsOneWidget);
  });

  testWidgets('"En uno de mis grupos" goes to the groups list', (tester) async {
    await _pump(tester, _signedIn(superUser: true));
    await tester.tap(find.text('Crear evento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('En uno de mis grupos'));
    await tester.pumpAndSettle();
    expect(find.text('groups'), findsOneWidget);
  });

  // Last: the card's closed state lives for the whole app session.
  testWidgets('closing the organizer card hides it', (tester) async {
    await _pump(
      tester,
      _signedIn(superUser: true),
      child: const OrganizerCtaCard(),
    );
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pump();
    expect(find.text('¿Organizas partidos?'), findsNothing);
  });
}
