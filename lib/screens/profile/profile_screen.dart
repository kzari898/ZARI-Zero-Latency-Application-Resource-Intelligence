// ============================================================
//  screens/profile/profile_screen.dart  – v4
//  Complete Profile: User identity, ZARI Preferences,
//  Interactive Green Mode, Prediction Summary, System Info & Auth.
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/action_engine_service.dart';
import '../../services/app_prefs_service.dart';
import '../../services/firebase_service.dart';
import '../../services/green_mode_service.dart';
import '../../services/profile_service.dart';
import '../../services/sqlite_service.dart';
import '../../widgets/avatar_picker_dialog.dart';

// ── Provider for Dynamic Prediction & Profile Stats ───────────
final _profileSummaryProvider =
    FutureProvider.family<PredictionSummary, String>((ref, uid) async {
  ref.watch(appPrefsProvider);
  ref.watch(actionEngineProvider);
  final db = DatabaseHelper.instance;
  return db.getPredictionSummary(uid);
});

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  bool _editing = false;

  final _fullNameCtrl = TextEditingController();
  final _nicknameCtrl = TextEditingController();
  final _ageCtrl      = TextEditingController();
  final _bioCtrl      = TextEditingController();
  String _workStart   = '09:00';
  String _workEnd     = '18:00';

  late AnimationController _fadeCtrl;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    )..forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _fullNameCtrl.dispose();
    _nicknameCtrl.dispose();
    _ageCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  void _startEdit(UserProfile p) {
    _fullNameCtrl.text = p.fullName;
    _nicknameCtrl.text = p.nickname;
    _ageCtrl.text      = p.age?.toString() ?? '';
    _bioCtrl.text      = p.bio;
    _workStart         = p.workStartTime;
    _workEnd           = p.workEndTime;
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    await ref.read(profileServiceProvider.notifier).save(
      fullName:      _fullNameCtrl.text.trim(),
      nickname:      _nicknameCtrl.text.trim(),
      age:           int.tryParse(_ageCtrl.text.trim()),
      bio:           _bioCtrl.text.trim(),
      workStartTime: _workStart,
      workEndTime:   _workEnd,
    );
    setState(() => _editing = false);
  }

  Future<void> _pickPhoto(String? currentPhoto) async {
    await AvatarPickerDialog.show(
      context,
      currentPhotoPath: currentPhoto,
      onPhotoSelected: (path) async {
        await ref.read(profileServiceProvider.notifier).save(
          photoPath: path ?? '',
        );
      },
    );
  }

  Future<void> _pickTime(BuildContext context, bool isStart) async {
    final initial = isStart ? _workStart : _workEnd;
    final parts = initial.split(':');
    final initialTime = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 9,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );

    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );

    if (picked != null) {
      final formatted = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (isStart) {
          _workStart = formatted;
        } else {
          _workEnd = formatted;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc     = ref.watch(firebaseServiceProvider);
    final user    = svc.currentUser;
    final theme   = Theme.of(context);
    final isDark  = theme.brightness == Brightness.dark;
    final profile = ref.watch(profileServiceProvider);

    final p       = profile.value ?? const UserProfile();
    final uid     = user?.uid ?? 'local_user';
    final email   = user?.email ?? 'Not signed in';
    final joined  = user?.metadata.creationTime;
    final joinStr = joined != null ? DateFormat('MMMM d, y').format(joined) : 'August 2026';

    final displayName = p.displayNameWithNickname.isNotEmpty
        ? p.displayNameWithNickname
        : (user?.displayName ?? 'ZARI User');
    final initial = p.name.isNotEmpty ? p.name[0].toUpperCase() : 'Z';

    return FadeTransition(
      opacity: CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut),
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(32),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Header Bar ──────────────────────────────
                  Row(
                    children: [
                      ShaderMask(
                        shaderCallback: (b) => GlassConstants.cyanGradient.createShader(b),
                        child: Text(
                          'PROFILE',
                          style: theme.textTheme.headlineLarge?.copyWith(
                            color: Colors.white,
                            letterSpacing: 5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (!_editing)
                        OutlinedButton.icon(
                          onPressed: () => _startEdit(p),
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text('EDIT PROFILE'),
                        ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        onPressed: () async {
                          await svc.signOut();
                          ref.read(profileServiceProvider.notifier).reset();
                          ref.invalidate(profileServiceProvider);
                          if (context.mounted) context.go(AppRoutes.welcome);
                        },
                        icon: const Icon(Icons.logout_rounded, size: 16),
                        label: const Text('SIGN OUT'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: GlassConstants.neonRed,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // ── User Identity Card ──────────────────────
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [const Color(0xFF1C2128), const Color(0xFF12151A)]
                            : [GlassConstants.violetFill, Colors.white],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: GlassConstants.largeRadius,
                      border: Border.all(
                        color: (isDark ? const Color(0xFF262B33) : GlassConstants.borderPrimary).withValues(alpha: 0.3),
                      ),
                      boxShadow: GlassConstants.accentShadow,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Avatar with direct camera/file picker trigger
                        GestureDetector(
                          onTap: () => _pickPhoto(p.photoPath),
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              p.photoPath != null && p.photoPath!.isNotEmpty && File(p.photoPath!).existsSync()
                                  ? CircleAvatar(
                                      radius: 50,
                                      backgroundImage: FileImage(File(p.photoPath!)),
                                    )
                                  : CircleAvatar(
                                      radius: 50,
                                      backgroundColor: GlassConstants.neonViolet,
                                      child: Text(
                                        initial,
                                        style: const TextStyle(
                                          fontSize: 40,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: GlassConstants.neonViolet,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isDark ? const Color(0xFF12151A) : Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayName,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.email_outlined, size: 14, color: GlassConstants.neonViolet),
                                  const SizedBox(width: 6),
                                  Text(
                                    email,
                                    style: const TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 12,
                                      color: GlassConstants.neonViolet,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  _InfoChip(
                                    Icons.cake_rounded,
                                    p.age != null ? '${p.age} years' : 'Age not set',
                                    GlassConstants.neonCyan,
                                  ),
                                  _InfoChip(
                                    Icons.calendar_today_rounded,
                                    'Joined $joinStr',
                                    GlassConstants.neonGreen,
                                  ),
                                  _InfoChip(
                                    Icons.cloud_done_rounded,
                                    user != null ? 'Firebase Auth' : 'Local Mode',
                                    GlassConstants.neonViolet,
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

                  // ── Edit Profile View ───────────────────────
                  if (_editing) ...[
                    _SectionCard(
                      title: 'EDIT PROFILE DETAILS',
                      icon: Icons.edit_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _fullNameCtrl,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: const InputDecoration(
                                    labelText: 'Full Legal Name',
                                    prefixIcon: Icon(Icons.person_rounded),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: TextField(
                                  controller: _nicknameCtrl,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: const InputDecoration(
                                    labelText: 'Preferred Call Name (Nickname)',
                                    prefixIcon: Icon(Icons.badge_rounded),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _ageCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Age',
                                    prefixIcon: Icon(Icons.cake_rounded),
                                    suffixText: 'years',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: (isDark ? const Color(0xFF1C2128) : GlassConstants.inputBackground),
                                    borderRadius: GlassConstants.smallRadius,
                                    border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.access_time_rounded, size: 16, color: GlassConstants.neonCyan),
                                      const SizedBox(width: 8),
                                      const Text('Working Hours:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                      const Spacer(),
                                      TextButton(
                                        onPressed: () => _pickTime(context, true),
                                        child: Text(_workStart),
                                      ),
                                      const Text('–'),
                                      TextButton(
                                        onPressed: () => _pickTime(context, false),
                                        child: Text(_workEnd),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _bioCtrl,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Bio & Notes',
                              prefixIcon: Icon(Icons.notes_rounded),
                              alignLabelWithHint: true,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              TextButton(
                                onPressed: () => setState(() => _editing = false),
                                child: const Text('Cancel'),
                              ),
                              const Spacer(),
                              ElevatedButton.icon(
                                onPressed: _save,
                                icon: const Icon(Icons.save_rounded, size: 16),
                                label: const Text('SAVE CHANGES'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: GlassConstants.neonViolet,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // ── Bio Section (if present) ──────────────
                    if (p.bio.isNotEmpty) ...[
                      _SectionCard(
                        title: 'ABOUT / BIO',
                        icon: Icons.notes_rounded,
                        child: Text(p.bio, style: theme.textTheme.bodyLarge),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // ── ZARI Preferences Personalization Card ──
                    _ZariPreferencesCard(profile: p),
                    const SizedBox(height: 16),

                    // ── ZARI Statistics & Prediction Summary ───
                    ref.watch(_profileSummaryProvider(uid)).when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (summary) => _ZariStatsModule(
                        summary: summary,
                        isGreen: ref.watch(greenModeProvider),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Account Details Card ──────────────────
                    _SectionCard(
                      title: 'ACCOUNT & SECURITY',
                      icon: Icons.shield_rounded,
                      child: Column(
                        children: [
                          _DetailRow('Account Created', joinStr),
                          const Divider(height: 20),
                          _DetailRow('Firebase UID', user?.uid ?? '—', mono: true),
                          const Divider(height: 20),
                          _DetailRow('Email Verified', user?.emailVerified == true ? 'Yes ✓' : 'No'),
                          const Divider(height: 20),
                          _DetailRow(
                            'Sign-in Provider',
                            user?.providerData.isNotEmpty == true ? user!.providerData.first.providerId : 'Password',
                            mono: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── System Information Card ───────────────
                    const _SystemInfoCard(),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── ZARI Preferences Personalization Card ─────────────────────
class _ZariPreferencesCard extends ConsumerWidget {
  final UserProfile profile;
  const _ZariPreferencesCard({required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(
          color: (isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
          width: 1.5,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: GlassConstants.neonViolet.withValues(alpha: 0.12),
                  borderRadius: GlassConstants.smallRadius,
                ),
                child: const Icon(Icons.tune_rounded, size: 16, color: GlassConstants.neonViolet),
              ),
              const SizedBox(width: 10),
              Text(
                'ZARI PREFERENCES',
                style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.2),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => context.go(AppRoutes.settings),
                icon: const Icon(Icons.settings_outlined, size: 14),
                label: const Text('ALL SETTINGS →', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          const Divider(height: 20),

          // Working hours row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: GlassConstants.neonCyan.withValues(alpha: 0.10),
                  borderRadius: GlassConstants.smallRadius,
                ),
                child: const Icon(Icons.schedule_rounded, size: 16, color: GlassConstants.neonCyan),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Preferred Working Hours', style: theme.textTheme.bodyLarge),
                    Text('High-intensity prediction & context tracking window', style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: GlassConstants.neonCyan.withValues(alpha: 0.12),
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.3)),
                ),
                child: Text(
                  '${profile.workStartTime} — ${profile.workEndTime}',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: GlassConstants.neonCyan,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20),

          // Prediction Assistance Switch
          _PrefSwitchRow(
            icon: Icons.psychology_rounded,
            title: 'Prediction Assistance',
            subtitle: 'Real-time next-app anticipation and smart suggestions',
            value: profile.predictionAssistance,
            color: GlassConstants.neonViolet,
            onChanged: (val) => ref.read(profileServiceProvider.notifier).save(predictionAssistance: val),
          ),
          const Divider(height: 20),

          // Application Pre-loading Switch
          _PrefSwitchRow(
            icon: Icons.rocket_launch_rounded,
            title: 'Application Pre-loading',
            subtitle: 'Warm-up predicted application memory in background',
            value: profile.appPreloading,
            color: GlassConstants.neonGreen,
            onChanged: (val) => ref.read(profileServiceProvider.notifier).save(appPreloading: val),
          ),
          const Divider(height: 20),

          // Context Awareness Switch
          _PrefSwitchRow(
            icon: Icons.sensors_rounded,
            title: 'Context Awareness',
            subtitle: 'Evaluate RAM, battery, thermal, and network features',
            value: profile.contextAwareness,
            color: GlassConstants.neonAmber,
            onChanged: (val) => ref.read(profileServiceProvider.notifier).save(contextAwareness: val),
          ),
        ],
      ),
    );
  }
}

class _PrefSwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;

  const _PrefSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: GlassConstants.smallRadius,
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.bodyLarge),
              Text(subtitle, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: color,
          activeTrackColor: color.withValues(alpha: 0.25),
        ),
      ],
    );
  }
}

// ── ZARI Statistics & Prediction Summary Module ───────────────
class _ZariStatsModule extends StatelessWidget {
  final PredictionSummary summary;
  final bool isGreen;

  const _ZariStatsModule({
    required this.summary,
    required this.isGreen,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(
          color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
          width: 1.5,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: GlassConstants.neonCyan.withValues(alpha: 0.12),
                  borderRadius: GlassConstants.smallRadius,
                ),
                child: const Icon(Icons.analytics_rounded, size: 16, color: GlassConstants.neonCyan),
              ),
              const SizedBox(width: 10),
              Text(
                'ZARI TELEMETRY & PREDICTION SUMMARY',
                style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.2),
              ),
            ],
          ),
          const Divider(height: 20),

          // ── Interactive Green Mode Module Card ─────────────
          InkWell(
            onTap: () => context.go(AppRoutes.greenMode),
            borderRadius: GlassConstants.defaultRadius,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isGreen
                    ? (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill)
                    : (isDark ? const Color(0xFF171B21) : GlassConstants.cardBackground),
                borderRadius: GlassConstants.defaultRadius,
                border: Border.all(
                  color: isGreen ? GlassConstants.borderSuccess : (isDark ? const Color(0xFF262B33) : GlassConstants.borderMedium),
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isGreen
                          ? GlassConstants.neonGreen.withValues(alpha: 0.15)
                          : (isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill),
                      borderRadius: GlassConstants.smallRadius,
                    ),
                    child: Icon(
                      isGreen ? Icons.eco_rounded : Icons.eco_outlined,
                      size: 20,
                      color: isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              '🌿 Green Mode',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: (isGreen ? GlassConstants.neonGreen : const Color(0xFF8A929E)).withValues(alpha: 0.15),
                                borderRadius: GlassConstants.pillRadius,
                              ),
                              child: Text(
                                isGreen ? 'ACTIVE (15s Poll)' : 'OFF (3s Poll)',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: isGreen ? GlassConstants.neonGreen : const Color(0xFF8A929E),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isGreen
                              ? 'Energy saving enabled. Polling at 15s interval.'
                              : 'Full performance mode active. Polling every 3s.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => context.go(AppRoutes.greenMode),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 12),
                    label: const Text('MANAGE'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Metrics Grid ──────────────────────────────────
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _StatTile(
                icon: Icons.psychology_rounded,
                label: 'Predictions Made',
                value: '${summary.totalInferences}',
                color: GlassConstants.neonViolet,
                onTap: () => context.go(AppRoutes.inference),
              ),
              _StatTile(
                icon: Icons.check_circle_outline_rounded,
                label: 'Successful',
                value: '${summary.successfulInferences}',
                color: GlassConstants.neonGreen,
                onTap: () => context.go(AppRoutes.inference),
              ),
              _StatTile(
                icon: Icons.verified_rounded,
                label: 'Model Accuracy',
                value: summary.accuracyFormatted,
                color: GlassConstants.neonCyan,
                onTap: () => context.go(AppRoutes.inference),
              ),
              _StatTile(
                icon: Icons.rocket_launch_rounded,
                label: 'Apps Pre-loaded',
                value: '${summary.preloadsCount}',
                color: GlassConstants.neonAmber,
                onTap: () => context.go(AppRoutes.inference),
              ),
              _StatTile(
                icon: Icons.receipt_long_rounded,
                label: 'Logs Recorded',
                value: '${summary.totalLogs}',
                color: GlassConstants.neonViolet,
                onTap: () => context.go(AppRoutes.logs),
              ),
              _StatTile(
                icon: Icons.schedule_rounded,
                label: 'Active Schedules',
                value: '${summary.totalSchedules}',
                color: GlassConstants.neonCyan,
                onTap: () => context.go(AppRoutes.scheduler),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: GlassConstants.smallRadius,
      child: Container(
        width: 140,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: GlassConstants.smallRadius,
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 9,
                color: color.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _InfoChip(this.icon, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SectionCard({required this.title, required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(
          color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
          width: 1.5,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: GlassConstants.neonViolet),
              const SizedBox(width: 8),
              Text(title, style: theme.textTheme.labelSmall),
            ],
          ),
          const Divider(height: 20),
          child,
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label, value;
  final bool mono;
  const _DetailRow(this.label, this.value, {this.mono = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontFamily: mono ? 'JetBrainsMono' : null,
              fontSize: mono ? 11 : 14,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFFE6E8EB) : GlassConstants.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

// ── System Info Card ──────────────────────────────────────────
class _SystemInfoCard extends StatelessWidget {
  const _SystemInfoCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(
          color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
          width: 1.5,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.computer_rounded, size: 14, color: GlassConstants.neonGreen),
              const SizedBox(width: 8),
              Text('SYSTEM ARCHITECTURE', style: theme.textTheme.labelSmall),
            ],
          ),
          const Divider(height: 20),
          _DetailRow('Platform', 'Windows Desktop (Win32 / x64)'),
          const Divider(height: 16),
          _DetailRow('Application Release', 'v1.0.0 (Thesis Release Build)'),
          const Divider(height: 16),
          _DetailRow('Machine Learning Model', 'Random Forest + Neural Network (TFLite)'),
          const Divider(height: 16),
          _DetailRow('Storage Engine', 'SQLite (Local Encrypted) + Firebase Sync'),
          const Divider(height: 16),
          _DetailRow('Context Vector Features', '12-dimensional telemetry vector'),
          const Divider(height: 16),
          _DetailRow('Execution Mode', 'Zero-cloud, on-device native inference'),
        ],
      ),
    );
  }
}
