// ============================================================
//  services/email_address_validator.dart
//  Checks an email address BEFORE an account is created:
//    1. well-formed address
//    2. common domain typos  (gmial.com -> "did you mean gmail.com?")
//    3. disposable / throw-away inbox providers are refused
//    4. the domain can actually receive mail (DNS MX lookup)
//
//  This rejects fake domains early. It cannot prove that one mailbox
//  (e.g. someone@gmail.com) exists - mail providers hide that on
//  purpose. That final proof is the verification link: the account
//  cannot be used until the link in the email is clicked.
//
//  The MX lookup uses DNS-over-HTTPS (Google, then Cloudflare) and
//  sends only the domain part, never the full address. If DNS is
//  unreachable the check is skipped (not failed) and the
//  verification email still decides.
// ============================================================

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

final emailAddressValidatorProvider =
    Provider<EmailAddressValidator>((ref) => EmailAddressValidator());

enum EmailCheckStatus { ok, invalidFormat, disposable, noMailServer, typo }

class EmailCheckResult {
  final EmailCheckStatus status;
  final String message;
  /// Corrected address for [EmailCheckStatus.typo].
  final String? suggestion;
  /// True when DNS could not be reached and the domain was not checked.
  final bool dnsSkipped;

  const EmailCheckResult(this.status, this.message, {this.suggestion, this.dnsSkipped = false});

  bool get isOk => status == EmailCheckStatus.ok;
}

class EmailAddressValidator {
  EmailAddressValidator({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static final _format = RegExp(
      r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?"
      r'(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*\.[A-Za-z]{2,}$');

  /// Frequent misspellings of the big providers.
  static const Map<String, String> _typos = {
    'gmial.com': 'gmail.com', 'gamil.com': 'gmail.com', 'gmai.com': 'gmail.com',
    'gmail.co': 'gmail.com', 'gmail.con': 'gmail.com', 'gmail.cm': 'gmail.com',
    'gmaill.com': 'gmail.com', 'gnail.com': 'gmail.com', 'gmal.com': 'gmail.com',
    'hotmial.com': 'hotmail.com', 'hotmal.com': 'hotmail.com', 'hotmail.co': 'hotmail.com',
    'hotmail.con': 'hotmail.com', 'yaho.com': 'yahoo.com', 'yahooo.com': 'yahoo.com',
    'yahoo.co': 'yahoo.com', 'yahoo.con': 'yahoo.com', 'outlok.com': 'outlook.com',
    'outllook.com': 'outlook.com', 'outlook.co': 'outlook.com', 'outlook.con': 'outlook.com',
    'iclod.com': 'icloud.com', 'icloud.co': 'icloud.com',
  };

  /// Well-known disposable inbox domains (not exhaustive).
  static const Set<String> _disposable = {
    'mailinator.com', '10minutemail.com', '10minutemail.net', 'guerrillamail.com',
    'guerrillamail.net', 'guerrillamailblock.com', 'sharklasers.com', 'grr.la',
    'tempmail.com', 'temp-mail.org', 'temp-mail.io', 'tempmail.net', 'tempail.com',
    'yopmail.com', 'yopmail.net', 'trashmail.com', 'trashmail.de', 'getnada.com',
    'nada.email', 'dispostable.com', 'maildrop.cc', 'throwawaymail.com', 'fakeinbox.com',
    'moakt.com', 'emailondeck.com', 'mintemail.com', 'mohmal.com', 'burnermail.io',
    '1secmail.com', '1secmail.net', 'spamgourmet.com', 'mailnesia.com', 'mytemp.email',
    'tempr.email', 'discard.email', 'mailcatch.com', 'inboxkitten.com', 'emailfake.com',
    'fakemail.net', 'mail.tm', 'tmail.ws', 'tmpmail.org', 'tmpmail.net',
  };

  /// Providers known to accept mail; skips the DNS round-trip for them.
  static const Set<String> _knownGood = {
    'gmail.com', 'googlemail.com', 'outlook.com', 'hotmail.com', 'live.com', 'msn.com',
    'yahoo.com', 'icloud.com', 'me.com', 'proton.me', 'protonmail.com', 'aol.com',
    'zoho.com', 'gmx.com', 'yandex.com', 'mail.com',
  };

  static String _domainOf(String email) => email.substring(email.lastIndexOf('@') + 1).toLowerCase();

  /// Fast, offline checks (format, typo, disposable). Good for form validators.
  EmailCheckResult checkSyntax(String rawEmail) {
    final email = rawEmail.trim();
    if (email.isEmpty || email.length > 254 || !_format.hasMatch(email) || email.contains('..')) {
      return const EmailCheckResult(EmailCheckStatus.invalidFormat, 'Please enter a valid email address.');
    }
    final domain = _domainOf(email);
    final fix = _typos[domain];
    if (fix != null) {
      final suggestion = '${email.substring(0, email.lastIndexOf('@'))}@$fix';
      return EmailCheckResult(EmailCheckStatus.typo, 'Did you mean $suggestion?', suggestion: suggestion);
    }
    if (_disposable.contains(domain) ||
        _disposable.any((d) => domain.endsWith('.$d'))) {
      return const EmailCheckResult(EmailCheckStatus.disposable,
          'Temporary or disposable email addresses are not allowed. Please use your real email.');
    }
    return const EmailCheckResult(EmailCheckStatus.ok, '');
  }

  /// Full check: offline rules, then "can this domain receive email?" via DNS.
  Future<EmailCheckResult> check(String rawEmail) async {
    final syntax = checkSyntax(rawEmail);
    if (!syntax.isOk) return syntax;

    final domain = _domainOf(rawEmail.trim());
    if (_knownGood.contains(domain)) return syntax;

    final canReceive = await domainAcceptsMail(domain);
    if (canReceive == null) {
      return const EmailCheckResult(EmailCheckStatus.ok, '', dnsSkipped: true);
    }
    if (!canReceive) {
      return EmailCheckResult(EmailCheckStatus.noMailServer,
          'The domain "$domain" cannot receive email. Please check the address.');
    }
    return syntax;
  }

  /// true = domain has mail servers, false = it does not (or does not exist),
  /// null = could not find out (offline, DNS blocked).
  Future<bool?> domainAcceptsMail(String domain) async {
    for (final url in [
      'https://dns.google/resolve?name=${Uri.encodeComponent(domain)}&type=MX',
      'https://cloudflare-dns.com/dns-query?name=${Uri.encodeComponent(domain)}&type=MX',
    ]) {
      try {
        final res = await _client
            .get(Uri.parse(url), headers: {'Accept': 'application/dns-json'})
            .timeout(const Duration(seconds: 6));
        if (res.statusCode != 200) continue;
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final status = json['Status'];
        if (status == 3) return false;            // NXDOMAIN: domain does not exist
        if (status != 0) continue;                // SERVFAIL etc.: try the next resolver
        final answers = (json['Answer'] as List?) ?? const [];
        final mx = answers
            .whereType<Map>()
            .where((a) => a['type'] == 15)        // 15 = MX
            .map((a) => '${a['data']}'.trim())
            .toList();
        // "0 ." is a Null MX (RFC 7505): the domain explicitly accepts no mail.
        final usable = mx.where((d) => !RegExp(r'^\d+\s+\.?$').hasMatch(d));
        return usable.isNotEmpty;
      } catch (_) {
        continue;
      }
    }
    return null;
  }
}
