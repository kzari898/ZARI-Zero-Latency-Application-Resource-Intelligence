// ============================================================
//  core/constants/email_config.dart
//  Direct In-App SMTP Configuration (No Serverless Required)
// ============================================================

abstract final class EmailConfig {
  /// The Gmail address that will send OTP and verification emails to users.
  /// Replace with your real sender email address:
  static const String smtpSenderEmail = 'kzari898@gmail.com';

  /// The 16-character Google App Password generated from:
  /// https://myaccount.google.com/apppasswords
  /// Replace with your generated App Password:
  static const String smtpAppPassword = 'ylwz sqrs ygsi aulh';

  /// Display name shown to recipients in their inbox
  static const String smtpSenderName = 'Z.A.R.I. Security';

  /// SMTP Server configuration for Gmail
  static const String smtpHost = 'smtp.gmail.com';
  static const int smtpPort = 465; // SSL port (or 587 for TLS)

  /// Google Cloud OAuth2 Credentials for Instant 1-Second Gmail REST API Dispatch
  static const String googleClientId =
      '368695119312-m6mg1m52ichrferslateahb988c52rma.apps.googleusercontent.com';
  static const String googleClientSecret = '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';
  static const String googleRefreshToken =
      '1//04f6YR-Pbr6mgCgYIARAAGAQSNwF-L9IrEQFW7UVli_CETynBgpLxyNtFwZTV8ze51-G0glp2b-TrZ5UeubWb63aejDLo0hiDNvg';
}
