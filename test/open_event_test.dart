import 'package:flutter_test/flutter_test.dart';
import 'package:proplay/utils/app_paths.dart';
import 'package:proplay/utils/auth_redirect.dart';
import 'package:proplay/utils/manage_event.dart';
import 'package:proplay/utils/shell_nav.dart';

void main() {
  test('only a superUser may create an open event', () {
    expect(canCreateOpenEvent(superUser: true), isTrue);
    expect(canCreateOpenEvent(superUser: false), isFalse);
  });

  test(
    'createEventPath: no group is the open form, a group keeps its path',
    () {
      expect(createEventPath(), '/create-event');
      expect(createEventPath(''), '/create-event');
      expect(createEventPath('g1'), '/group/g1/create-event');
    },
  );

  test('/create-event is superUser only; guests sign in first', () {
    expect(adminRedirect(superUser: false, location: '/create-event'), '/');
    expect(adminRedirect(superUser: true, location: '/create-event'), isNull);
    expect(
      authRedirect(
        loggedIn: false,
        location: '/create-event',
        target: '/create-event',
      ),
      authPath('/login', from: '/create-event'),
    );
  });

  test('/create-event belongs to Explorar, without the bottom bar', () {
    expect(activeSection('/create-event'), 'explore');
    expect(showsBottomNav('/create-event'), isFalse);
  });
}
