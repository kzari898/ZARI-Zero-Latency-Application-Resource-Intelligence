// ============================================================
//  screens/settings/account_security_screen.dart
//  Dedicated Account Security & Password Management Screen
//  ZARI – Cyber Glass Theme & Authentication Engine
// ============================================================

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/firebase_service.dart';
import '../../widgets/glass_card.dart';

class AccountSecurityScreen extends ConsumerStatefulWidget {
  const AccountSecurityScreen({super.key});

  @override
  ConsumerState<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends ConsumerState<AccountSecurityScreen> {
  // ── Form keys ───────────────────────────────────────────────
  final _passwordFormKey = GlobalKey<FormState>();
  final _emailFormKey = GlobalKey<FormState>();

  // ── Password controllers ─────────────────────────────────────
  final _currentPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  // ── Email update controllers ─────────────────────────────────
  final _emailAuthPasswordCtrl = TextEditingController();
  final _newEmailCtrl = TextEditingController();

  // ── Visibility toggles ───────────────────────────────────────
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _obscureEmailAuth = true;

  // ── Loading states ───────────────────────────────────────────
  bool _isChangingPassword = false;
  bool _isSendingReset = false;
  bool _isUpdatingEmail = false;
  bool _isResendingVerification = false;
  bool _isReloadingUser = false;

  @override
  void dispose() {
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _emailAuthPasswordCtrl.dispose();
    _newEmailCtrl.dispose();
    super.dispose();
  }

  // ── Refresh user state ───────────────────────────────────────
  Future<void> _refreshUserState() async {
    setState(() => _isReloadingUser = true);
    try {
      final user = ref.read(firebaseServiceProvider).currentUser;
      if (user != null) {
        await user.reload();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🔄 Account status refreshed.'),
            backgroundColor: GlassConstants.neonCyan,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to refresh: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isReloadingUser = false);
    }
  }

  // ── Resend verification email ────────────────────────────────
  Future<void> _resendVerificationEmail() async {
    final user = ref.read(firebaseServiceProvider).currentUser;
    final email = user?.email;
    if (email == null || email.isEmpty) return;

    setState(() => _isResendingVerification = true);
    try {
      await ref.read(firebaseServiceProvider).resendActivationEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('📨 Verification email dispatched to $email'),
            backgroundColor: GlassConstants.neonGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error sending verification email: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isResendingVerification = false);
    }
  }

  // ── Change Password ──────────────────────────────────────────
  Future<void> _changePassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;

    setState(() => _isChangingPassword = true);
    final firebase = ref.read(firebaseServiceProvider);

    try {
      await firebase.changePassword(
        currentPassword: _currentPasswordCtrl.text.trim(),
        newPassword: _newPasswordCtrl.text.trim(),
      );

      if (mounted) {
        _currentPasswordCtrl.clear();
        _newPasswordCtrl.clear();
        _confirmPasswordCtrl.clear();
        _passwordFormKey.currentState?.reset();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Password updated successfully!'),
            backgroundColor: GlassConstants.neonGreen,
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        String msg = 'Failed to update password.';
        switch (e.code) {
          case 'wrong-password':
          case 'invalid-credential':
            msg = '❌ Current password is incorrect.';
            break;
          case 'weak-password':
            msg = '❌ The new password is too weak (min 6 characters).';
            break;
          case 'requires-recent-login':
            msg = '⚠️ Security requirement: Please sign in again before changing password.';
            break;
          case 'user-not-found':
            msg = '❌ User account not found.';
            break;
          case 'network-request-failed':
            msg = '❌ Network error. Please check your internet connection.';
            break;
          default:
            msg = '❌ Error: ${e.message ?? e.code}';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error updating password: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isChangingPassword = false);
    }
  }

  // ── Send Password Reset Email ────────────────────────────────
  Future<void> _sendPasswordReset() async {
    final user = ref.read(firebaseServiceProvider).currentUser;
    final email = user?.email;
    if (email == null || email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ No active email associated with this session.'),
          backgroundColor: GlassConstants.neonRed,
        ),
      );
      return;
    }

    setState(() => _isSendingReset = true);
    try {
      await ref.read(firebaseServiceProvider).sendPasswordReset(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('📨 Password reset link sent to $email'),
            backgroundColor: GlassConstants.neonCyan,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Failed to send reset email: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingReset = false);
    }
  }

  // ── Update Email Address ─────────────────────────────────────
  Future<void> _updateEmailAddress() async {
    if (!_emailFormKey.currentState!.validate()) return;

    setState(() => _isUpdatingEmail = true);
    final firebase = ref.read(firebaseServiceProvider);

    try {
      await firebase.updateEmailAddress(
        currentPassword: _emailAuthPasswordCtrl.text.trim(),
        newEmail: _newEmailCtrl.text.trim(),
      );

      if (mounted) {
        final targetEmail = _newEmailCtrl.text.trim();
        _emailAuthPasswordCtrl.clear();
        _newEmailCtrl.clear();
        _emailFormKey.currentState?.reset();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('📨 Verification sent to $targetEmail. Please verify to complete email update.'),
            backgroundColor: GlassConstants.neonGreen,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        String msg = 'Failed to update email.';
        switch (e.code) {
          case 'wrong-password':
          case 'invalid-credential':
            msg = '❌ Current password is incorrect.';
            break;
          case 'email-already-in-use':
            msg = '❌ This email address is already registered to another account.';
            break;
          case 'invalid-email':
            msg = '❌ The provided email address format is invalid.';
            break;
          case 'requires-recent-login':
            msg = '⚠️ Security requirement: Please sign in again before updating email.';
            break;
          default:
            msg = '❌ Error: ${e.message ?? e.code}';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error updating email: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingEmail = false);
    }
  }

  // ── Sign Out Confirmation Dialog ─────────────────────────────
  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14162A),
        shape: RoundedRectangleBorder(
          borderRadius: GlassConstants.largeRadius,
          side: const BorderSide(color: GlassConstants.neonRed, width: 1.5),
        ),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: GlassConstants.neonRed),
            SizedBox(width: 10),
            Text('Sign Out of ZARI?', style: TextStyle(color: Colors.white, fontSize: 16)),
          ],
        ),
        content: const Text(
          'You will be signed out of your account on this device. Local offline prediction logs will remain saved locally.',
          style: TextStyle(color: Color(0xFF9AA0C2), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: GlassConstants.neonRed),
            child: const Text('SIGN OUT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(firebaseServiceProvider).signOut();
      if (mounted) {
        context.go(AppRoutes.welcome);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final user = ref.watch(firebaseServiceProvider).currentUser;
    final email = user?.email ?? 'Offline / Local Session';
    final isEmailUser = user != null && user.email != null && user.email!.isNotEmpty;
    final isVerified = user?.emailVerified ?? false;
    final createdAt = user?.metadata.creationTime;
    final createdStr = createdAt != null ? DateFormat('MMMM d, y • HH:mm').format(createdAt) : 'Unknown';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top Bar / Breadcrumb ─────────────────────────────
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => context.go(AppRoutes.settings),
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
                label: const Text('BACK TO SETTINGS'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: GlassConstants.neonCyan,
                  side: const BorderSide(color: GlassConstants.neonCyan),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              const Spacer(),
              if (isEmailUser)
                IconButton(
                  onPressed: _isReloadingUser ? null : _refreshUserState,
                  icon: _isReloadingUser
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: GlassConstants.neonCyan),
                        )
                      : const Icon(Icons.refresh_rounded, color: GlassConstants.neonCyan),
                  tooltip: 'Refresh Account Status',
                ),
            ],
          ),
          const SizedBox(height: 20),

          // Header Title
          ShaderMask(
            shaderCallback: (b) => GlassConstants.cyanGradient.createShader(b),
            child: Text(
              'ACCOUNT & SECURITY',
              style: theme.textTheme.headlineLarge?.copyWith(
                color: Colors.white,
                letterSpacing: 4,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Manage your authentication credentials, update password, verify email, and configure access security.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 28),

          // ── Section 1: Active Account Identity & Verification ─
          GlassCard(
            padding: const EdgeInsets.all(24),
            backgroundColor: isDark ? const Color(0xFF14162A) : Colors.white,
            borderColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.badge_rounded, size: 18, color: GlassConstants.neonCyan),
                    const SizedBox(width: 10),
                    Text(
                      'ACTIVE ACCOUNT PROFILE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.2,
                        color: GlassConstants.neonCyan,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: GlassConstants.neonCyan.withValues(alpha: 0.12),
                        borderRadius: GlassConstants.smallRadius,
                        border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.25)),
                      ),
                      child: const Icon(Icons.person_rounded, size: 28, color: GlassConstants.neonCyan),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                email,
                                style: const TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: (isVerified ? GlassConstants.neonGreen : GlassConstants.neonAmber).withValues(alpha: 0.12),
                                  borderRadius: GlassConstants.pillRadius,
                                  border: Border.all(
                                    color: (isVerified ? GlassConstants.neonGreen : GlassConstants.neonAmber).withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isVerified ? Icons.verified_rounded : Icons.warning_amber_rounded,
                                      size: 13,
                                      color: isVerified ? GlassConstants.neonGreen : GlassConstants.neonAmber,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      isVerified ? 'VERIFIED' : 'UNVERIFIED',
                                      style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: isVerified ? GlassConstants.neonGreen : GlassConstants.neonAmber,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'UID: ${user?.uid ?? "local_user"}  •  Created: $createdStr',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (isEmailUser && !isVerified) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: GlassConstants.neonAmber.withValues(alpha: 0.08),
                      borderRadius: GlassConstants.smallRadius,
                      border: Border.all(color: GlassConstants.neonAmber.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.mark_email_unread_rounded, size: 18, color: GlassConstants.neonAmber),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Your email address is unverified. Verify your email to secure your account and enable instant cloud recovery.',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          onPressed: _isResendingVerification ? null : _resendVerificationEmail,
                          icon: _isResendingVerification
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                )
                              : const Icon(Icons.send_rounded, size: 13),
                          label: const Text('RESEND LINK'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: GlassConstants.neonAmber,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Section 2: Password Management ───────────────────
          GlassCard(
            padding: const EdgeInsets.all(24),
            backgroundColor: isDark ? const Color(0xFF14162A) : Colors.white,
            borderColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.lock_reset_rounded, size: 18, color: GlassConstants.neonCyan),
                    const SizedBox(width: 10),
                    Text(
                      'CHANGE PASSWORD',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.2,
                        color: GlassConstants.neonCyan,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                if (!isEmailUser)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Password management is disabled in Offline Mode. Sign in with an email account to modify security credentials.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: GlassConstants.neonAmber),
                    ),
                  )
                else
                  Form(
                    key: _passwordFormKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Current Password
                        TextFormField(
                          controller: _currentPasswordCtrl,
                          obscureText: _obscureCurrent,
                          decoration: InputDecoration(
                            labelText: 'Current Password',
                            hintText: 'Enter your active password to authenticate',
                            prefixIcon: const Icon(Icons.key_rounded, size: 18),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureCurrent ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              onPressed: () => setState(() => _obscureCurrent = !_obscureCurrent),
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Please enter your current password.';
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        // New Password
                        TextFormField(
                          controller: _newPasswordCtrl,
                          obscureText: _obscureNew,
                          decoration: InputDecoration(
                            labelText: 'New Password',
                            hintText: 'Minimum 6 characters',
                            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureNew ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              onPressed: () => setState(() => _obscureNew = !_obscureNew),
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Please enter a new password.';
                            if (v.trim().length < 6) return 'Password must be at least 6 characters.';
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        // Confirm New Password
                        TextFormField(
                          controller: _confirmPasswordCtrl,
                          obscureText: _obscureConfirm,
                          decoration: InputDecoration(
                            labelText: 'Confirm New Password',
                            hintText: 'Re-enter your new password',
                            prefixIcon: const Icon(Icons.lock_rounded, size: 18),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureConfirm ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Please confirm your new password.';
                            if (v.trim() != _newPasswordCtrl.text.trim()) return 'Passwords do not match.';
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),

                        // Action buttons
                        Row(
                          children: [
                            ElevatedButton.icon(
                              onPressed: _isChangingPassword ? null : _changePassword,
                              icon: _isChangingPassword
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.check_rounded, size: 16),
                              label: Text(_isChangingPassword ? 'SAVING...' : 'UPDATE PASSWORD'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: GlassConstants.neonCyan,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                              ),
                            ),
                            const SizedBox(width: 14),
                            OutlinedButton.icon(
                              onPressed: _isSendingReset ? null : _sendPasswordReset,
                              icon: _isSendingReset
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.mail_outline_rounded, size: 16),
                              label: const Text('Forgot Current Password? Send Reset Email'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: isDark ? const Color(0xFFB0B5DF) : GlassConstants.textMuted,
                                side: BorderSide(
                                  color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Section 3: Email Address Management ──────────────
          GlassCard(
            padding: const EdgeInsets.all(24),
            backgroundColor: isDark ? const Color(0xFF14162A) : Colors.white,
            borderColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.alternate_email_rounded, size: 18, color: GlassConstants.neonViolet),
                    const SizedBox(width: 10),
                    Text(
                      'UPDATE EMAIL ADDRESS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.2,
                        color: GlassConstants.neonViolet,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                if (!isEmailUser)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Email update is disabled in Offline Mode.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: GlassConstants.neonAmber),
                    ),
                  )
                else
                  Form(
                    key: _emailFormKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: _emailAuthPasswordCtrl,
                          obscureText: _obscureEmailAuth,
                          decoration: InputDecoration(
                            labelText: 'Current Password',
                            hintText: 'Enter current password to verify identity',
                            prefixIcon: const Icon(Icons.key_rounded, size: 18),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureEmailAuth ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              onPressed: () => setState(() => _obscureEmailAuth = !_obscureEmailAuth),
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Please enter your current password.';
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _newEmailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'New Email Address',
                            hintText: 'e.g. user@domain.com',
                            prefixIcon: Icon(Icons.email_outlined, size: 18),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Please enter a new email address.';
                            if (!v.contains('@') || !v.contains('.')) return 'Please enter a valid email address.';
                            if (v.trim().toLowerCase() == email.toLowerCase()) {
                              return 'New email must be different from current email.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: _isUpdatingEmail ? null : _updateEmailAddress,
                          icon: _isUpdatingEmail
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.mark_email_read_rounded, size: 16),
                          label: Text(_isUpdatingEmail ? 'PROCESSING...' : 'UPDATE EMAIL ADDRESS'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: GlassConstants.neonViolet,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Section 4: Sign Out / Danger Zone ────────────────
          GlassCard(
            padding: const EdgeInsets.all(24),
            backgroundColor: isDark ? const Color(0xFF14162A) : Colors.white,
            borderColor: GlassConstants.neonRed.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 18, color: GlassConstants.neonRed),
                    SizedBox(width: 10),
                    Text(
                      'ACCOUNT SESSION & SIGN OUT',
                      style: TextStyle(
                        letterSpacing: 1.2,
                        color: GlassConstants.neonRed,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Sign out of your active session on this workstation. Telemetry collection and local model inference will continue in local mode.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(width: 16),
                    OutlinedButton.icon(
                      onPressed: _confirmSignOut,
                      icon: const Icon(Icons.logout_rounded, size: 16, color: GlassConstants.neonRed),
                      label: const Text('SIGN OUT', style: TextStyle(color: GlassConstants.neonRed, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: GlassConstants.neonRed),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // Footer
          Center(
            child: Text(
              'Z.A.R.I. Security Engine  •  Firebase Auth 256-bit AES  •  Win32 Desktop',
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                color: GlassConstants.neonCyan,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
