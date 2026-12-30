import 'dart:convert';

import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mask = BodyMask();

  group('BodyMask', () {
    test('hides a refresh token in a JSON body', () {
      final out = mask.apply('{"token":"secret-value","client_id":"app"}');
      expect(out, isNot(contains('secret-value')));
      final decoded = jsonDecode(out!) as Map<String, dynamic>;
      expect(decoded['token'], '***');
      expect(decoded['client_id'], 'app', reason: 'only sensitive keys are hidden');
    });

    test('hides it in a form-encoded body too', () {
      final out = mask.apply('grant_type=refresh_token&refresh_token=secret-value&x=1');
      expect(out, isNot(contains('secret-value')));
      expect(out, contains('grant_type=refresh_token'), reason: 'a value is not a key');
      expect(out, contains('x=1'));
    });

    test('the key is matched however it is spelled', () {
      for (final key in <String>[
        'refresh_token',
        'refreshToken',
        'Refresh-Token',
        'REFRESHTOKEN',
      ]) {
        final out = mask.apply(jsonEncode(<String, String>{key: 'secret-value'}));
        expect(out, isNot(contains('secret-value')), reason: '$key was left in the clear');
      }
    });

    test('reaches nested objects and lists', () {
      final out = mask.apply(
        jsonEncode(<String, Object>{
          'data': <String, Object>{
            'user': <String, String>{'password': 'secret-value'},
            'sessions': <Map<String, String>>[
              <String, String>{'access_token': 'secret-value'},
            ],
          },
        }),
      );
      expect(out, isNot(contains('secret-value')));
    });

    test('the usual credential keys are covered out of the box', () {
      for (final key in <String>[
        'token',
        'access_token',
        'refresh_token',
        'id_token',
        'password',
        'client_secret',
        'api_key',
        'authorization',
        'otp',
      ]) {
        final out = mask.apply(jsonEncode(<String, String>{key: 'secret-value'}));
        expect(out, isNot(contains('secret-value')), reason: '$key is a credential');
      }
    });

    test('a non-credential key keeps its value', () {
      final out = mask.apply('{"email":"a@b.c","count":2}');
      expect(out, contains('a@b.c'));
      expect(out, contains('2'));
    });

    test('text it cannot parse is left exactly as it was', () {
      const html = '<html><body>hello token</body></html>';
      expect(mask.apply(html), html, reason: 'guessing inside free text would corrupt it');
      expect(mask.apply(''), '');
      expect(mask.apply(null), isNull);
    });

    test('invalid JSON is left alone rather than half-rewritten', () {
      const broken = '{"token":"secret-value"';
      expect(mask.apply(broken), broken);
    });

    test('switched off, nothing is touched', () {
      const off = BodyMask(enabled: false);
      expect(off.apply('{"token":"secret-value"}'), '{"token":"secret-value"}');
    });

    test('the keys and the replacement are configurable', () {
      const custom = BodyMask(keys: <String>{'ssn'}, maskValue: '[hidden]');
      final out = custom.apply('{"ssn":"123","token":"secret-value"}')!;
      expect(out, contains('[hidden]'));
      expect(out, contains('secret-value'), reason: 'a custom set replaces the default');
    });
  });
}
