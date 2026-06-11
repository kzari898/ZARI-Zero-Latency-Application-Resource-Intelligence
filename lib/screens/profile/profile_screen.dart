// ============================================================
//  screens/profile/profile_screen.dart  – v3
//  Full user profile: avatar, name, email, age, joined date,
//  edit mode, sign-out, ZARI stats, system info.
// ============================================================
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/firebase_service.dart';
import '../../services/green_mode_service.dart';
import '../../services/profile_service.dart';
import '../../services/sqlite_service.dart';

// ── Stats data model ──────────────────────────────────────────
class _ProfileStats {
  final int totalLogs;
  final int totalSchedules;
  final int totalInferences;
  const _ProfileStats({
    required this.totalLogs,
    required this.totalSchedules,
    required this.totalInferences,
  });
}

// ── Provider ─────────────────────────────────────────────────
final _profileStatsProvider =
    FutureProvider.family<_ProfileStats, String>((ref, uid) async {
  final db = DatabaseHelper.instance;
  final logs       = await db.getAllLogs(uid);
  final schedules  = await db.getAllSchedules();
  return _ProfileStats(
    totalLogs:       logs.length,
    totalSchedules:  schedules.length,
    totalInferences: 0, // inference_history count would go here
  );
});

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  bool _editing = false;
  final _nameCtrl = TextEditingController();
  final _ageCtrl  = TextEditingController();
  final _bioCtrl  = TextEditingController();
  late AnimationController _fadeCtrl;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 500))..forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _nameCtrl.dispose(); _ageCtrl.dispose(); _bioCtrl.dispose();
    super.dispose();
  }

  void _startEdit(UserProfile p) {
    _nameCtrl.text = p.name;
    _ageCtrl.text  = p.age?.toString() ?? '';
    _bioCtrl.text  = p.bio;
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    await ref.read(profileServiceProvider.notifier).save(
      name: _nameCtrl.text.trim(),
      age:  int.tryParse(_ageCtrl.text.trim()),
      bio:  _bioCtrl.text.trim(),
    );
    setState(() => _editing = false);
  }

  Future<void> _pickPhoto() async {
    // Temporarily bypassing FilePicker due to compilation issues.
    // final result = await FilePicker.platform
    //     .pickFiles(type: FileType.image, allowMultiple: false);
    // if (result?.files.single.path != null) {
    //   await ref.read(profileServiceProvider.notifier)
    //       .save(photoPath: result!.files.single.path);
    // }
  }

  @override
  Widget build(BuildContext context) {
    final svc     = ref.watch(firebaseServiceProvider);
    final user    = svc.currentUser;
    final theme   = Theme.of(context);
    final profile = ref.watch(profileServiceProvider);

    final p       = profile.value ?? const UserProfile();
    final displayName = p.name.isNotEmpty
        ? p.name
        : (user?.displayName ?? 'ZARI User');
    final email   = user?.email ?? 'Not signed in';
    final joined  = user?.metadata.creationTime;
    final joinStr = joined != null
        ? DateFormat('MMMM d, y').format(joined)
        : '—';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'Z';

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
                  // ── Header ────────────────────────────────
                  Row(children: [
                    ShaderMask(
                      shaderCallback: (b) =>
                          GlassConstants.cyanGradient.createShader(b),
                      child: Text('PROFILE',
                          style: theme.textTheme.headlineLarge?.copyWith(
                            color: Colors.white, letterSpacing: 5,
                            fontWeight: FontWeight.w800)),
                    ),
                    const Spacer(),
                    if (!_editing)
                      OutlinedButton.icon(
                        onPressed: () => _startEdit(p),
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: const Text('EDIT'),
                      ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await svc.signOut();
                        if (context.mounted) context.go(AppRoutes.welcome);
                      },
                      icon: const Icon(Icons.logout_rounded, size: 16),
                      label: const Text('SIGN OUT'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: GlassConstants.neonRed,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 28),

                  // ── Avatar + basic info ──────────────────
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [GlassConstants.violetFill, Colors.white],
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                      ),
                      borderRadius: GlassConstants.largeRadius,
                      border: Border.all(
                          color: GlassConstants.borderPrimary.withValues(alpha: 0.3)),
                      boxShadow: GlassConstants.accentShadow,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Avatar
                        GestureDetector(
                          onTap: _pickPhoto,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              p.photoPath != null
                                  ? CircleAvatar(radius: 50,
                                      backgroundImage:
                                          FileImage(File(p.photoPath!)))
                                  : CircleAvatar(
                                      radius: 50,
                                      backgroundColor: GlassConstants.neonViolet,
                                      child: Text(initial,
                                          style: const TextStyle(
                                              fontSize: 40,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white))),
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: GlassConstants.neonViolet,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                                child: const Icon(Icons.camera_alt_rounded,
                                    size: 12, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(displayName,
                                  style: theme.textTheme.headlineMedium?.copyWith(
                                    fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Row(children: [
                                const Icon(Icons.email_outlined, size: 14,
                                    color: GlassConstants.neonViolet),
                                const SizedBox(width: 6),
                                Text(email,
                                    style: const TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 12,
                                        color: GlassConstants.neonViolet)),
                              ]),
                              const SizedBox(height: 16),
                              Wrap(spacing: 12, runSpacing: 8, children: [
                                _InfoChip(Icons.cake_rounded,
                                    p.age != null ? '${p.age} years' : 'Age not set',
                                    GlassConstants.neonCyan),
                                _InfoChip(Icons.calendar_today_rounded,
                                    'Joined $joinStr',
                                    GlassConstants.neonGreen),
                                _InfoChip(Icons.cloud_done_rounded,
                                    user != null ? 'Firebase Auth' : 'Offline',
                                    GlassConstants.neonViolet),
                              ]),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Edit / Info fields ──────────────────
                  if (_editing) ...[
                    _SectionCard(
                      title: 'EDIT PROFILE',
                      icon: Icons.edit_rounded,
                      child: Column(children: [
                        TextField(controller: _nameCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Display Name',
                                prefixIcon: Icon(Icons.person_rounded))),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _ageCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Age',
                              prefixIcon: Icon(Icons.cake_rounded),
                              suffixText: 'years'),
                        ),
                        const SizedBox(height: 12),
                        TextField(controller: _bioCtrl,
                            maxLines: 3,
                            decoration: const InputDecoration(
                                labelText: 'Bio',
                                prefixIcon: Icon(Icons.notes_rounded),
                                alignLabelWithHint: true)),
                        const SizedBox(height: 20),
                        Row(children: [
                          TextButton(
                              onPressed: () =>
                                  setState(() => _editing = false),
                              child: const Text('Cancel')),
                          const Spacer(),
                          ElevatedButton.icon(
                            onPressed: _save,
                            icon: const Icon(Icons.save_rounded, size: 16),
                            label: const Text('SAVE CHANGES'),
                          ),
                        ]),
                      ]),
                    ),
                  ] else ...[
                    if (p.bio.isNotEmpty)
                      _SectionCard(
                        title: 'BIO',
                        icon: Icons.notes_rounded,
                        child: Text(p.bio, style: theme.textTheme.bodyLarge),
                      ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'ACCOUNT DETAILS',
                      icon: Icons.info_rounded,
                      child: Column(children: [
                        _DetailRow('Account Created', joinStr),
                        const Divider(height: 20),
                        _DetailRow('UID',
                            user?.uid ?? '—',
                            mono: true),
                        const Divider(height: 20),
                        _DetailRow('Email Verified',
                            user?.emailVerified == true ? 'Yes ✓' : 'No'),
                        const Divider(height: 20),
                        _DetailRow('Sign-in Provider',
                            user?.providerData.isNotEmpty == true
                                ? user!.providerData.first.providerId
                                : '—',
                            mono: true),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    // ── ZARI Stats ───────────────────────────
                    if (user != null)
                      ref.watch(_profileStatsProvider(user.uid)).when(
                        loading: () => const SizedBox.shrink(),
                        error: (_, __) => const SizedBox.shrink(),
                        data: (stats) => _ZariStatsCard(
                          stats: stats,
                          isGreen: ref.watch(greenModeProvider),
                          accountAgeDays: joined != null
                              ? DateTime.now().difference(joined).inDays
                              : 0,
                        ),
                      ),
                    const SizedBox(height: 12),
                    // ── System Info ──────────────────────────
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

class _InfoChip extends StatelessWidget {
  final IconData icon; final String label; final Color color;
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
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(
            fontFamily: 'JetBrainsMono', fontSize: 10,
            color: color, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title; final IconData icon; final Widget child;
  const _SectionCard({required this.title, required this.icon, required this.child});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: GlassConstants.borderWeak, width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 14, color: GlassConstants.neonViolet),
          const SizedBox(width: 8),
          Text(title, style: theme.textTheme.labelSmall),
        ]),
        const Divider(height: 20),
        child,
      ]),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label, value; final bool mono;
  const _DetailRow(this.label, this.value, {this.mono = false});
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: Text(label,
          style: Theme.of(context).textTheme.bodyMedium)),
      Flexible(child: Text(value,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontFamily: mono ? 'JetBrainsMono' : null,
            fontSize: mono ? 11 : 14,
            fontWeight: FontWeight.w600,
            color: GlassConstants.textPrimary,
          ))),
    ]);
  }
}

// ── ZARI Stats Card ───────────────────────────────────────────
class _ZariStatsCard extends StatelessWidget {
  final _ProfileStats stats;
  final bool isGreen;
  final int accountAgeDays;
  const _ZariStatsCard({
    required this.stats,
    required this.isGreen,
    required this.accountAgeDays,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: GlassConstants.borderWeak, width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.bar_chart_rounded, size: 14, color: GlassConstants.neonCyan),
          const SizedBox(width: 8),
          Text('ZARI STATISTICS', style: theme.textTheme.labelSmall),
        ]),
        const Divider(height: 20),
        // Stat grid
        Wrap(spacing: 12, runSpacing: 12, children: [
          _StatTile(
            icon: Icons.receipt_long_rounded,
            label: 'Logs Recorded',
            value: '${stats.totalLogs}',
            color: GlassConstants.neonViolet,
          ),
          _StatTile(
            icon: Icons.schedule_rounded,
            label: 'Schedules',
            value: '${stats.totalSchedules}',
            color: GlassConstants.neonCyan,
          ),
          _StatTile(
            icon: Icons.psychology_rounded,
            label: 'Inferences',
            value: '${stats.totalInferences}',
            color: GlassConstants.neonAmber,
          ),
          _StatTile(
            icon: Icons.calendar_today_rounded,
            label: 'Account Age',
            value: '${accountAgeDays}d',
            color: GlassConstants.neonGreen,
          ),
          _StatTile(
            icon: Icons.eco_rounded,
            label: 'Green Mode',
            value: isGreen ? 'ON' : 'OFF',
            color: isGreen ? GlassConstants.neonGreen : const Color(0xFF6B6F9A),
          ),
        ]),
      ]),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(height: 8),
        Text(value, style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: color,
        )),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 9,
          color: color.withValues(alpha: 0.7),
        )),
      ]),
    );
  }
}

// ── System Info Card ──────────────────────────────────────────
class _SystemInfoCard extends StatelessWidget {
  const _SystemInfoCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: GlassConstants.borderWeak, width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.computer_rounded, size: 14, color: GlassConstants.neonGreen),
          const SizedBox(width: 8),
          Text('SYSTEM INFO', style: theme.textTheme.labelSmall),
        ]),
        const Divider(height: 20),
        _DetailRow('Platform',     'Windows Desktop'),
        const Divider(height: 16),
        _DetailRow('App Version',  'v1.0.0 (FYP Build)'),
        const Divider(height: 16),
        _DetailRow('AI Model',     'TFLite Random Forest'),
        const Divider(height: 16),
        _DetailRow('Data Storage', 'SQLite + Firebase'),
        const Divider(height: 16),
        _DetailRow('Features',     '12-feature context vector'),
        const Divider(height: 16),
        _DetailRow('Prediction',   'On-device inference'),
      ]),
    );
  }
}

