import 'package:flutter_test/flutter_test.dart';
import 'package:proplay/utils/ticket_url_builder.dart';

void main() {
  test('event share url is a plain path (path URL strategy)', () {
    expect(eventShareUrl('abc'), 'https://proplayapp.com/events/abc');
  });

  test('whatsapp link carries title and url', () {
    final uri = whatsappShareUri('Pichanga & más', 'abc');
    expect(uri.host, 'wa.me');
    expect(
      uri.queryParameters['text'],
      'Pichanga & más\nhttps://proplayapp.com/events/abc',
    );
  });

  test('support whatsapp link uses the configured number', () {
    final uri = supportWhatsAppUri('Hola');
    expect(uri.toString(), 'https://wa.me/51960326190?text=Hola');
  });

  test('facebook link carries only the event url', () {
    final uri = facebookShareUri('abc');
    expect(uri.host, 'www.facebook.com');
    expect(uri.path, '/sharer/sharer.php');
    expect(uri.queryParameters['u'], 'https://proplayapp.com/events/abc');
  });

  test('facebook link encodes the url once', () {
    final s = facebookShareUri('a b').toString();
    expect(s, contains('u=https%3A%2F%2Fproplayapp.com%2Fevents%2Fa+b'));
    expect(s, isNot(contains('%2520')));
  });
}
