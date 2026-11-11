import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zari/services/email_address_validator.dart';

/// Fake DNS-over-HTTPS: domain -> MX records (null = NXDOMAIN).
EmailAddressValidator _withDns(Map<String, List<String>?> zone, {List<String>? queried}) {
  return EmailAddressValidator(
    client: MockClient((req) async {
      final name = req.url.queryParameters['name']!;
      queried?.add(name);
      if (!zone.containsKey(name)) return http.Response(jsonEncode({'Status': 0}), 200);
      final mx = zone[name];
      if (mx == null) return http.Response(jsonEncode({'Status': 3}), 200);
      return http.Response(
          jsonEncode({
            'Status': 0,
            'Answer': [for (final d in mx) {'name': name, 'type': 15, 'data': d}],
          }),
          200);
    }),
  );
}

void main() {
  group('offline checks', () {
    final v = EmailAddressValidator(client: MockClient((_) async => throw StateError('no network')));

    for (final bad in ['', 'plainaddress', 'a@b', 'a@@b.com', 'a b@c.com', 'a@b..com', '@gmail.com']) {
      test('rejects "$bad"', () => expect(v.checkSyntax(bad).status, EmailCheckStatus.invalidFormat));
    }

    test('accepts normal addresses', () {
      expect(v.checkSyntax('ali.khan+zari@uni.edu.pk').isOk, isTrue);
    });

    test('suggests a fix for gmail typo', () {
      final r = v.checkSyntax('ali@gmial.com');
      expect(r.status, EmailCheckStatus.typo);
      expect(r.suggestion, 'ali@gmail.com');
    });

    test('refuses disposable inboxes', () {
      expect(v.checkSyntax('x@mailinator.com').status, EmailCheckStatus.disposable);
      expect(v.checkSyntax('x@YOPMAIL.com').status, EmailCheckStatus.disposable);
    });
  });

  group('domain can receive mail', () {
    test('domain with MX records passes', () async {
      final v = _withDns({'uni.edu.pk': ['10 mx1.uni.edu.pk.']});
      expect((await v.check('a@uni.edu.pk')).isOk, isTrue);
    });

    test('domain that does not exist is refused', () async {
      final v = _withDns({'nowhere-xyz-123.com': null});
      final r = await v.check('a@nowhere-xyz-123.com');
      expect(r.status, EmailCheckStatus.noMailServer);
    });

    test('domain without MX records is refused', () async {
      final v = _withDns({'site-only.com': []});
      expect((await v.check('a@site-only.com')).status, EmailCheckStatus.noMailServer);
    });

    test('Null MX ("0 .") means no mail', () async {
      final v = _withDns({'nomail.example': ['0 .']});
      expect((await v.check('a@nomail.example')).status, EmailCheckStatus.noMailServer);
    });

    test('big providers skip the DNS lookup', () async {
      final queried = <String>[];
      final v = _withDns({}, queried: queried);
      expect((await v.check('a@gmail.com')).isOk, isTrue);
      expect(queried, isEmpty);
    });

    test('DNS unreachable -> not blocked, marked as skipped', () async {
      final v = EmailAddressValidator(client: MockClient((_) async => throw http.ClientException('offline')));
      final r = await v.check('a@uni.edu.pk');
      expect(r.isOk, isTrue);
      expect(r.dnsSkipped, isTrue);
    });
  });
}
