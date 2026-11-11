import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zari/services/auth_email_service.dart';

/// Records every request and answers with [respond].
class _Recorder {
  final List<http.Request> requests = [];
  final http.Response Function(http.Request req) respond;
  _Recorder(this.respond);
  MockClient get client => MockClient((req) async {
        requests.add(req);
        return respond(req);
      });
  Map<String, dynamic> body(int i) => jsonDecode(requests[i].body) as Map<String, dynamic>;
}

http.Response _ok([Map<String, dynamic> json = const {}]) => http.Response(jsonEncode(json), 200);
http.Response _err(String message) =>
    http.Response(jsonEncode({'error': {'code': 400, 'message': message}}), 400);

AuthEmailService _svc(_Recorder r) => AuthEmailService(client: r.client, apiKey: 'test-key');

void main() {
  group('password reset', () {
    test('posts PASSWORD_RESET with normalised email to Identity Toolkit', () async {
      final r = _Recorder((_) => _ok({'email': 'a@b.co'}));
      await _svc(r).sendPasswordResetEmail('  A@B.co ');
      expect(r.requests, hasLength(1));
      expect(r.requests[0].url.toString(),
          'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=test-key');
      expect(r.body(0), {'requestType': 'PASSWORD_RESET', 'email': 'a@b.co'});
    });

    test('invalid email fails without any request', () async {
      final r = _Recorder((_) => _ok());
      await expectLater(_svc(r).sendPasswordResetEmail('not-an-email'),
          throwsA(isA<AuthEmailException>().having((e) => e.code, 'code', 'INVALID_EMAIL')));
      expect(r.requests, isEmpty);
    });

    test('unknown email is treated as success (no account probing)', () async {
      final r = _Recorder((_) => _err('EMAIL_NOT_FOUND'));
      await _svc(r).sendPasswordResetEmail('nobody@example.com');
    });

    test('rate limit maps to a friendly message', () async {
      final r = _Recorder((_) => _err('TOO_MANY_ATTEMPTS_TRY_LATER : Try again later.'));
      await expectLater(
          _svc(r).sendPasswordResetEmail('a@b.co'),
          throwsA(isA<AuthEmailException>()
              .having((e) => e.code, 'code', 'TOO_MANY_ATTEMPTS_TRY_LATER')
              .having((e) => e.message, 'message', contains('Too many requests'))));
    });

    test('network failure maps to NETWORK', () async {
      final svc = AuthEmailService(
          client: MockClient((_) async => throw http.ClientException('offline')), apiKey: 'k');
      await expectLater(svc.sendPasswordResetEmail('a@b.co'),
          throwsA(isA<AuthEmailException>().having((e) => e.code, 'code', 'NETWORK')));
    });
  });

  group('activation resend with credentials (signed-out screen)', () {
    test('exchanges credentials for a token, then sends VERIFY_EMAIL', () async {
      final r = _Recorder((req) => req.url.path.endsWith('signInWithPassword')
          ? _ok({'idToken': 'tok-123', 'email': 'a@b.co'})
          : _ok({'email': 'a@b.co'}));
      await _svc(r).sendVerificationWithCredentials('A@b.co', 'pw123456');
      expect(r.requests, hasLength(2));
      expect(r.requests[0].url.path, endsWith('accounts:signInWithPassword'));
      expect(r.body(0), {'email': 'a@b.co', 'password': 'pw123456', 'returnSecureToken': true});
      expect(r.requests[1].url.path, endsWith('accounts:sendOobCode'));
      expect(r.body(1), {'requestType': 'VERIFY_EMAIL', 'idToken': 'tok-123'});
    });

    test('wrong password stops before sending', () async {
      final r = _Recorder((_) => _err('INVALID_LOGIN_CREDENTIALS'));
      await expectLater(
          _svc(r).sendVerificationWithCredentials('a@b.co', 'wrong'),
          throwsA(isA<AuthEmailException>()
              .having((e) => e.message, 'message', 'Incorrect email or password.')));
      expect(r.requests, hasLength(1));
    });

    test('empty password fails without any request', () async {
      final r = _Recorder((_) => _ok());
      await expectLater(_svc(r).sendVerificationWithCredentials('a@b.co', ''),
          throwsA(isA<AuthEmailException>().having((e) => e.code, 'code', 'MISSING_PASSWORD')));
      expect(r.requests, isEmpty);
    });
  });
}
