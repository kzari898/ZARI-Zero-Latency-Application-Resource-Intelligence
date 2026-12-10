// ============================================================
//  screens/profile/profile_screen.dart  – v5 (identity page)
//  Cover banner with the avatar over its edge, the working day on a
//  24 h strip, ZARI's three helpers as toggle tiles, the numbers
//  beside an accuracy ring, and account / build spec sheets.
// ============================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/action_engine_service.dart';
import '../../services/app_prefs_service.dart';
import '../../services/firebase_service.dart';
import '../../services/green_mode_service.dart';
import '../../models/user_class.dart';
import '../../services/profile_service.dart';
import '../../services/sqlite_service.dart';
import '../../widgets/avatar_picker_dialog.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';
import '../../core/motion/motion.dart';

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

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _editing = false;

  final _fullNameCtrl = TextEditingController();
  final _nicknameCtrl = TextEditingController();
  final _ageCtrl      = TextEditingController();
  final _bioCtrl      = TextEditingController();
  String _workStart   = '09:00';
  String _workEnd     = '18:00';


  @override
  void dispose() {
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
    final profile = ref.watch(profileServiceProvider);

    final p       = profile.value ?? const UserProfile();
    final uid     = user?.uid ?? 'local_user';
    final email   = user?.email ?? 'Not signed in';
    final joined  = user?.metadata.creationTime;
    final joinStr = joined != null ? DateFormat('MMMM d, y').format(joined) : '—';

    final displayName = p.displayNameWithNickname.isNotEmpty
        ? p.displayNameWithNickname
        : (user?.displayName ?? 'ZARI User');
    final initial = p.name.isNotEmpty ? p.name[0].toUpperCase() : 'Z';
    final g = pageGutter(context);

    Future<void> signOut() async {
      await svc.signOut();
      ref.read(profileServiceProvider.notifier).reset();
      ref.invalidate(profileServiceProvider);
      if (context.mounted) context.go(AppRoutes.welcome);
    }

    final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_editing)
        _EditCard(
          fullName: _fullNameCtrl, nickname: _nicknameCtrl, age: _ageCtrl, bio: _bioCtrl,
          workStart: _workStart, workEnd: _workEnd,
          onPickTime: (isStart) => _pickTime(context, isStart),
          onCancel: () => setState(() => _editing = false),
          onSave: _save,
        )
      else
        _DayCard(profile: p, onEdit: () => _startEdit(p)),
      const SizedBox(height: kSectionGap),
      _AssistTiles(profile: p),
    ]);

    final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ref.watch(_profileSummaryProvider(uid)).when(
        loading: () => const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
        error: (_, __) => const SizedBox.shrink(),
        data: (s) => _NumbersCard(summary: s),
      ),
      const SizedBox(height: kSectionGap),
      _GreenRow(isGreen: ref.watch(greenModeProvider), seconds: ref.watch(greenIntervalProvider)),
    ]);

    // Two spec sheets side by side, same height, under the two columns.
    final specs = SplitRow(breakpoint: 760, equalHeight: true, children: [
      _SpecSheet(title: 'Account', icon: Icons.verified_user_outlined, rows: [
        ('Created', joinStr, false),
        ('Email verified', user?.emailVerified == true ? 'Yes' : 'No', false),
        ('Sign-in', user?.providerData.isNotEmpty == true ? user!.providerData.first.providerId : 'password', true),
        ('User ID', user?.uid ?? '—', true),
      ], copyLast: user != null),
      const _SpecSheet(title: 'This build', icon: Icons.developer_board_outlined, rows: [
        ('Platform', 'Windows desktop, x64', false),
        ('Release', 'v1.0.0 (thesis build)', false),
        ('Models', 'Random forest + neural net (TFLite)', false),
        ('Storage', 'SQLite on device, Firebase sync', false),
        ('Features', '12-value context vector', false),
        ('Inference', 'On device, no cloud calls', false),
      ]),
    ]);

    return Entrance(
      id: 'profile',
      child: CustomScrollView(slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(g, 10, g, g + 8),
          sliver: SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Cover(
                name: displayName,
                email: email,
                initial: initial,
                photoPath: p.photoPath,
                onPhoto: () => _pickPhoto(p.photoPath),
                chips: [
                  if (p.age != null) (Icons.cake_outlined, '${p.age} years'),
                  ((p.userClass ?? UserClass.general).icon, (p.userClass ?? UserClass.general).badge),
                  (Icons.event_outlined, 'Joined $joinStr'),
                  (user != null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, user != null ? 'Synced account' : 'Local mode'),
                  (Icons.work_outline_rounded, '${p.workStartTime}–${p.workEndTime}'),
                ],
                actions: [
                  if (!_editing)
                    OutlinedButton.icon(
                      onPressed: () => _startEdit(p),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit profile'),
                    ),
                  TextButton.icon(
                    onPressed: signOut,
                    icon: const Icon(Icons.logout_rounded, size: 16),
                    label: const Text('Sign out'),
                    style: TextButton.styleFrom(foregroundColor: GlassConstants.neonRed),
                  ),
                ],
              ),
              if (!_editing && p.bio.isNotEmpty) ...[
                const SizedBox(height: kSectionGap),
                _Quote(text: p.bio),
              ],
              const SizedBox(height: kSectionGap),
              SplitRow(breakpoint: 1080, flex: const [3, 2], children: [left, right]),
              const SizedBox(height: kSectionGap),
              specs,
            ]),
          ),
        ),
      ]),
    );
  }
}

// ── Cover banner + identity ───────────────────────────────────
class _Cover extends StatelessWidget {
  final String name, email, initial;
  final String? photoPath;
  final VoidCallback onPhoto;
  final List<(IconData, String)> chips;
  final List<Widget> actions;
  const _Cover({
    required this.name, required this.email, required this.initial, required this.photoPath,
    required this.onPhoto, required this.chips, required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const bannerH = 150.0, avatarR = 54.0;
    final hasPhoto = photoPath != null && photoPath!.isNotEmpty && File(photoPath!).existsSync();

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? GlassConstants.darkCard : GlassConstants.cardBackground,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: isDark ? GlassConstants.darkBorder : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Banner: accent wash and contour lines, the account's backdrop.
        SizedBox(
          height: bannerH,
          child: Stack(children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                    colors: [scheme.primary.withValues(alpha: isDark ? 0.40 : 0.28), GlassConstants.neonCyan.withValues(alpha: isDark ? 0.22 : 0.14)],
                  ),
                ),
              ),
            ),
            Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Contours(scheme.onSurface.withValues(alpha: isDark ? 0.10 : 0.08))))),
            Positioned(
              left: 24, top: 22,
              child: Text('PROFILE', style: GoogleFonts.dmMono(fontSize: 11, letterSpacing: 2.4, color: scheme.onSurface.withValues(alpha: 0.65))),
            ),
            Positioned(right: 24, top: 16, child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Transform.translate(
              offset: const Offset(0, -avatarR * 0.8),
              child: Tooltip(
                message: 'Change photo',
                child: InkWell(
                  onTap: onPhoto,
                  customBorder: const CircleBorder(),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: isDark ? GlassConstants.darkCard : GlassConstants.cardBackground, shape: BoxShape.circle),
                    child: Stack(alignment: Alignment.bottomRight, children: [
                      CircleAvatar(
                        radius: avatarR,
                        backgroundColor: scheme.primary,
                        backgroundImage: hasPhoto ? FileImage(File(photoPath!)) : null,
                        child: hasPhoto ? null : Text(initial, style: TextStyle(fontSize: 42, fontWeight: FontWeight.w700, color: scheme.onPrimary)),
                      ),
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: scheme.onSurface,
                          shape: BoxShape.circle,
                          border: Border.all(color: isDark ? GlassConstants.darkCard : GlassConstants.cardBackground, width: 3),
                        ),
                        child: Icon(Icons.photo_camera_outlined, size: 14, color: scheme.surface),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 22),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineLarge?.copyWith(fontSize: 32, letterSpacing: -0.8)),
                  const SizedBox(height: 2),
                  Text(email, style: GoogleFonts.dmMono(fontSize: 13, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (icon, text) in chips)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          borderRadius: GlassConstants.pillRadius,
                          border: Border.all(color: scheme.onSurface.withValues(alpha: 0.12)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon, size: 14, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 6),
                          Text(text, style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurface)),
                        ]),
                      ),
                  ]),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Topographic-style wavy lines across the banner.
class _Contours extends CustomPainter {
  final Color color;
  _Contours(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.2;
    for (var k = 0; k < 9; k++) {
      final path = Path();
      final base = size.height * (k / 8) - 10;
      for (var x = 0.0; x <= size.width; x += 8) {
        final y = base + math.sin(x / 90 + k * 0.7) * 14 + math.cos(x / 41 + k) * 5;
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_Contours o) => o.color != color;
}

class _Quote extends StatelessWidget {
  final String text;
  const _Quote({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: theme.colorScheme.primary, width: 3)),
      ),
      child: Text(text, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w400, height: 1.5, fontStyle: FontStyle.italic)),
    );
  }
}

// ── Your day: a 24 h strip with the working window ────────────
class _DayCard extends StatelessWidget {
  final UserProfile profile;
  final VoidCallback onEdit;
  const _DayCard({required this.profile, required this.onEdit});

  static double _h(String hhmm) {
    final parts = hhmm.split(':');
    return (int.tryParse(parts[0]) ?? 0) + (parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) / 60 : 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final start = _h(profile.workStartTime), end = _h(profile.workEndTime);
    final now = DateTime.now();
    final nowH = now.hour + now.minute / 60;
    final hours = (end >= start ? end - start : 24 - start + end);
    final atWork = end >= start ? (nowH >= start && nowH < end) : (nowH >= start || nowH < end);

    return GlassCard(
      padding: kCardPadding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Your day', style: theme.textTheme.titleMedium),
          const Spacer(),
          TextButton(onPressed: onEdit, child: const Text('Change hours')),
        ]),
        const SizedBox(height: 4),
        Text(
          atWork
              ? 'You are inside your working hours. ZARI tracks context most closely now.'
              : 'Outside working hours. ZARI still predicts, with your evening habits.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 22),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          double x(double h) => w * (h / 24);
          Widget band(double from, double to) => Positioned(
                left: x(from), width: math.max(2, x(to) - x(from)), top: 18, height: 26,
                child: DecoratedBox(decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(8),
                )),
              );
          return SizedBox(
            height: 70,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(left: 0, right: 0, top: 18, height: 26, child: DecoratedBox(decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(8),
              ))),
              if (end >= start) band(start, end) else ...[band(start, 24), band(0, end)],
              Positioned(
                left: x(nowH) - 1, top: 10, width: 2, height: 42,
                child: Container(color: scheme.onSurface),
              ),
              Positioned(
                left: (x(nowH) - 24).clamp(0.0, w - 48), top: -6, width: 48,
                child: Text('now', textAlign: TextAlign.center, style: GoogleFonts.dmMono(fontSize: 10, color: scheme.onSurface)),
              ),
              for (final h in const [0, 6, 12, 18, 24])
                Positioned(
                  left: (x(h.toDouble()) - 14).clamp(0.0, w - 28), width: 28, top: 52,
                  child: Text(h.toString().padLeft(2, '0'), textAlign: TextAlign.center,
                      style: GoogleFonts.dmMono(fontSize: 10, color: scheme.onSurfaceVariant)),
                ),
            ]),
          );
        }),
        const SizedBox(height: 12),
        Row(children: [
          _Figure(value: profile.workStartTime, label: 'starts'),
          const SizedBox(width: 28),
          _Figure(value: profile.workEndTime, label: 'ends'),
          const SizedBox(width: 28),
          _Figure(value: '${hours.toStringAsFixed(hours % 1 == 0 ? 0 : 1)} h', label: 'a day'),
        ]),
      ]),
    );
  }
}

class _Figure extends StatelessWidget {
  final String value, label;
  const _Figure({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
      Text(label, style: theme.textTheme.bodySmall),
    ]);
  }
}

// ── Edit form ─────────────────────────────────────────────────
class _EditCard extends StatelessWidget {
  final TextEditingController fullName, nickname, age, bio;
  final String workStart, workEnd;
  final ValueChanged<bool> onPickTime;
  final VoidCallback onCancel;
  final Future<void> Function() onSave;
  const _EditCard({
    required this.fullName, required this.nickname, required this.age, required this.bio,
    required this.workStart, required this.workEnd, required this.onPickTime,
    required this.onCancel, required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget pair(Widget a, Widget b) => LayoutBuilder(builder: (context, c) => c.maxWidth < 520
        ? Column(children: [a, const SizedBox(height: 14), b])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)]));

    return GlassCard(
      borderColor: theme.colorScheme.primary.withValues(alpha: 0.5),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Edit your details', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('ZARI greets you by your nickname and learns hardest inside your working hours.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 20),
        pair(
          TextField(controller: fullName, textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline_rounded))),
          TextField(controller: nickname, textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nickname', prefixIcon: Icon(Icons.badge_outlined))),
        ),
        const SizedBox(height: 14),
        pair(
          TextField(controller: age, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Age', prefixIcon: Icon(Icons.cake_outlined), suffixText: 'years')),
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Working hours', prefixIcon: Icon(Icons.schedule_rounded)),
            child: Row(children: [
              TextButton(onPressed: () => onPickTime(true), child: Text(workStart)),
              const Text('to'),
              TextButton(onPressed: () => onPickTime(false), child: Text(workEnd)),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        TextField(controller: bio, maxLines: 3,
            decoration: const InputDecoration(labelText: 'About you', prefixIcon: Icon(Icons.notes_rounded), alignLabelWithHint: true)),
        const SizedBox(height: 20),
        Row(children: [
          TextButton(onPressed: onCancel, child: const Text('Cancel')),
          const Spacer(),
          FilledButton.icon(onPressed: onSave, icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Save changes')),
        ]),
      ]),
    );
  }
}

// ── What ZARI does for you: three big toggles ─────────────────
class _AssistTiles extends ConsumerWidget {
  final UserProfile profile;
  const _AssistTiles({required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final svc = ref.read(profileServiceProvider.notifier);
    final tiles = [
      (Icons.psychology_outlined, 'Predictions', 'Guess the next app and suggest it.', profile.predictionAssistance, GlassConstants.neonViolet,
          (bool v) => svc.save(predictionAssistance: v)),
      (Icons.rocket_launch_outlined, 'Preloading', 'Warm the guessed app in memory.', profile.appPreloading, GlassConstants.neonGreen,
          (bool v) => svc.save(appPreloading: v)),
      (Icons.sensors_rounded, 'Context', 'Read RAM, battery, heat and network.', profile.contextAwareness, GlassConstants.neonAmber,
          (bool v) => svc.save(contextAwareness: v)),
    ];
    // In a card like its neighbours, so its title starts on the same line as theirs.
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('What ZARI does for you', style: theme.textTheme.titleMedium),
          const Spacer(),
          TextButton(onPressed: () => context.go(AppRoutes.settings), child: const Text('All settings')),
        ]),
        const SizedBox(height: 12),
        AutoGrid(
          minTileWidth: 170,
          children: [
            for (final (icon, title, body, on, color, onChanged) in tiles)
              _ToggleTile(icon: icon, title: title, body: body, on: on, color: color, onChanged: onChanged),
          ],
        ),
      ]),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final bool on;
  final Color color;
  final ValueChanged<bool> onChanged;
  const _ToggleTile({required this.icon, required this.title, required this.body, required this.on, required this.color, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Semantics(
      toggled: on,
      label: title,
      child: InkWell(
        onTap: () => onChanged(!on),
        borderRadius: GlassConstants.defaultRadius,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.panel),
          padding: kTilePadding,
          decoration: BoxDecoration(
            color: on ? color.withValues(alpha: isDark ? 0.14 : 0.08) : (isDark ? GlassConstants.darkCard : GlassConstants.cardBackground),
            borderRadius: GlassConstants.defaultRadius,
            border: Border.all(color: on ? color.withValues(alpha: 0.45) : (isDark ? GlassConstants.darkBorder : GlassConstants.borderWeak)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 38, height: 38,
                decoration: BoxDecoration(color: (on ? color : scheme.onSurfaceVariant).withValues(alpha: 0.14), shape: BoxShape.circle),
                child: Icon(icon, size: 19, color: on ? color : scheme.onSurfaceVariant),
              ),
              const Spacer(),
              Switch(value: on, onChanged: onChanged, activeThumbColor: color, activeTrackColor: color.withValues(alpha: 0.3)),
            ]),
            const SizedBox(height: 14),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(body, style: theme.textTheme.bodySmall),
            const SizedBox(height: 10),
            Text(on ? 'On' : 'Off', style: GoogleFonts.dmMono(fontSize: 11, letterSpacing: 1.2, color: on ? color : scheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}

// ── Your numbers ──────────────────────────────────────────────
class _NumbersCard extends StatelessWidget {
  final PredictionSummary summary;
  const _NumbersCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final acc = (summary.accuracy / 100).clamp(0.0, 1.0);
    final rows = [
      ('Predictions', '${summary.totalInferences}', AppRoutes.inference),
      ('Correct', '${summary.successfulInferences}', AppRoutes.inference),
      ('Apps preloaded', '${summary.preloadsCount}', AppRoutes.inference),
      ('Log entries', '${summary.totalLogs}', AppRoutes.logs),
      ('Schedules', '${summary.totalSchedules}', AppRoutes.scheduler),
    ];
    return GlassCard(
      padding: kCardPadding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Your numbers', style: theme.textTheme.titleMedium),
        const SizedBox(height: 18),
        Row(children: [
          SizedBox.square(
            dimension: 104,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: acc),
              duration: Motion.of(context, Motion.chart),
              curve: Motion.ease,
              builder: (_, v, __) => Stack(fit: StackFit.expand, children: [
                CircularProgressIndicator(
                  value: v, strokeWidth: 9, strokeCap: StrokeCap.round,
                  backgroundColor: scheme.onSurface.withValues(alpha: 0.07),
                  valueColor: AlwaysStoppedAnimation(scheme.primary),
                ),
                Center(child: Text(summary.accuracyFormatted, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Model accuracy', style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurface)),
              const SizedBox(height: 4),
              Text('Share of predictions you went on to open.', style: theme.textTheme.bodySmall),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        for (final (label, value, route) in rows)
          InkWell(
            onTap: () => context.go(route),
            borderRadius: GlassConstants.smallRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(children: [
                Text(label, style: theme.textTheme.bodyMedium),
                const Spacer(),
                AnimatedNumber(value, style: GoogleFonts.dmMono(fontSize: 15, color: scheme.onSurface)),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, size: 18, color: scheme.onSurfaceVariant),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _GreenRow extends StatelessWidget {
  final bool isGreen;
  final int seconds;
  const _GreenRow({required this.isGreen, required this.seconds});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = isGreen ? GlassConstants.neonGreen : theme.colorScheme.onSurfaceVariant;
    return GlassCard(
      onTap: () => context.go(AppRoutes.greenMode),
      padding: kCardPadding,
      child: Row(children: [
        Icon(isGreen ? Icons.eco_rounded : Icons.eco_outlined, color: c),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isGreen ? 'Green mode is on' : 'Green mode is off', style: theme.textTheme.titleSmall),
            Text(isGreen ? 'Checks every ${GreenIntervalNotifier.label(seconds)} to save power.' : 'Full speed: checks every 3 s.', style: theme.textTheme.bodySmall),
          ]),
        ),
        Icon(Icons.arrow_forward_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
      ]),
    );
  }
}

class _SpecSheet extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<(String, String, bool)> rows; // label, value, monospace
  final bool copyLast;
  const _SpecSheet({required this.title, required this.icon, required this.rows, this.copyLast = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Text(title, style: theme.textTheme.titleSmall),
        ]),
        const SizedBox(height: 8),
        for (var i = 0; i < rows.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              border: i == 0 ? null : Border(top: BorderSide(color: scheme.onSurface.withValues(alpha: 0.07))),
            ),
            child: Row(children: [
              SizedBox(width: 110, child: Text(rows[i].$1, style: theme.textTheme.bodySmall)),
              Expanded(
                child: Text(rows[i].$2, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: rows[i].$3
                        ? GoogleFonts.dmMono(fontSize: 12, color: scheme.onSurface)
                        : theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface)),
              ),
              if (copyLast && i == rows.length - 1)
                IconButton(
                  tooltip: 'Copy',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: rows[i].$2));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied'), duration: Duration(seconds: 1)));
                  },
                ),
            ]),
          ),
      ]),
    );
  }
}
