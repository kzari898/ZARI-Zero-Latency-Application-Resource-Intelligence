// ============================================================
//  screens/profile/profile_onboarding.dart
//  ZARI – Profile Onboarding & Setup Wizard
//  Steps (10 Screens):
//    0. Full Name (Mandatory, no skip)
//    1. Nickname / What to call you (Mandatory, no skip)
//    2. Profile Picture (Upload / Camera, CAN BE SKIPPED)
//    3. Age (Numeric, Mandatory, no skip)
//    4. Profile Type: General User / Power User / Gamer (Mandatory, presets settings)
//    5. Permission 1: Location Access
//    6. Permission 2: Background Data Collector
//    7. Permission 3: System Notifications
//    8. Permission 4: Reading Process Data
//    9. Welcome Screen (Celebration & 3-second auto-redirect to Dashboard)
// ============================================================

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../models/user_class.dart';
import '../../services/app_prefs_service.dart';
import '../../services/firebase_service.dart';
import '../../services/profile_service.dart';
import '../../widgets/avatar_picker_dialog.dart';
import '../../widgets/glass_card.dart';

class ProfileOnboardingScreen extends ConsumerStatefulWidget {
  const ProfileOnboardingScreen({super.key});

  @override
  ConsumerState<ProfileOnboardingScreen> createState() =>
      _ProfileOnboardingScreenState();
}

class _ProfileOnboardingScreenState
    extends ConsumerState<ProfileOnboardingScreen>
    with SingleTickerProviderStateMixin {
  final _pageCtrl = PageController();
  int _step = 0;

  final _fullNameCtrl = TextEditingController();
  final _nicknameCtrl = TextEditingController();
  final _ageCtrl      = TextEditingController();
  String? _photoPath;
  UserClass? _userClass;   // Step 4, required

  // 4 Dedicated Permissions state
  bool _permLocation       = true;
  bool _permDataCollector  = true;
  bool _permNotifications  = true;
  bool _permReadingData    = true;

  // Timer & Countdown for Welcome screen (Step 9)
  Timer? _countdownTimer;
  int _secondsRemaining = 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final uid = ref.read(firebaseServiceProvider).currentUser?.uid;
      if (uid == null) return;
      final p = ref.read(profileServiceProvider).value;
      if (p != null) {
        _fullNameCtrl.text = p.fullName;
        _nicknameCtrl.text = p.nickname;
        _ageCtrl.text      = p.age != null ? p.age.toString() : '';
        if (p.photoPath != null && p.photoPath!.isNotEmpty) {
          setState(() => _photoPath = p.photoPath);
        }
        if (p.userClass != null) setState(() => _userClass = p.userClass);
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pageCtrl.dispose();
    _fullNameCtrl.dispose();
    _nicknameCtrl.dispose();
    _ageCtrl.dispose();
    super.dispose();
  }

  void _showError(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
          backgroundColor: GlassConstants.neonRed.withValues(alpha: 0.95),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _next() {
    // Step 0 Validation: Full Name is mandatory (cannot skip)
    if (_step == 0) {
      final full = _fullNameCtrl.text.trim();
      if (full.length < 2) {
        _showError('Please enter your full name (at least 2 characters).');
        return;
      }
    }

    // Step 1 Validation: Nickname is mandatory (cannot skip)
    if (_step == 1) {
      final nick = _nicknameCtrl.text.trim();
      if (nick.length < 2) {
        _showError('Please enter what ZARI should call you (at least 2 characters).');
        return;
      }
    }

    // Step 2: Picture (Can be skipped or continued)

    // Step 3 Validation: Age is mandatory (cannot skip)
    if (_step == 3) {
      final ageText = _ageCtrl.text.trim();
      final age = int.tryParse(ageText);
      if (age == null || age < 5 || age > 120) {
        _showError('Please enter a valid age in years (e.g. 22).');
        return;
      }
    }

    // Step 4: a profile type must be chosen
    if (_step == 4 && _userClass == null) {
      _showError('Please choose the profile type that fits you best.');
      return;
    }

    // Step 8: Final Permission (Reading Process Data) -> Save & Proceed to Welcome Screen (Step 9)
    if (_step == 8) {
      _saveProfileAndProceedToWelcome();
      return;
    }

    // Advance Page
    setState(() => _step++);
    _pageCtrl.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  void _skipPhoto() {
    // Step 2: Skip photo selection
    setState(() => _step++);
    _pageCtrl.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  void _back() {
    if (_step == 0 || _step == 9) return;
    setState(() => _step--);
    _pageCtrl.previousPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _pickPhoto() async {
    await AvatarPickerDialog.show(
      context,
      currentPhotoPath: _photoPath,
      onPhotoSelected: (path) {
        setState(() => _photoPath = path);
      },
    );
  }

  Future<void> _saveProfileAndProceedToWelcome() async {
    // Save to ProfileService
    await ref.read(profileServiceProvider.notifier).save(
      fullName:  _fullNameCtrl.text.trim(),
      nickname:  _nicknameCtrl.text.trim(),
      age:       int.tryParse(_ageCtrl.text.trim()),
      photoPath: _photoPath,
      onboarded: true,
    );
    await ref.read(profileServiceProvider.notifier).setUserClass(_userClass ?? UserClass.general);
    // A permission switched off in steps 6-8 turns its feature off (location has no setting of its own).
    if (!_permDataCollector || !_permNotifications || !_permReadingData) {
      await ref.read(appPrefsProvider.notifier).updateSetting(
        contextAwarenessEnabled: _permDataCollector ? null : false,
        predictionNotifications: _permNotifications ? null : false,
        appTrackingEnabled:      _permReadingData ? null : false,
      );
    }

    if (!mounted) return;
    // Advance to Step 9 (Welcome screen)
    setState(() {
      _step = 9;
      _secondsRemaining = 3;
    });

    _pageCtrl.animateToPage(
      9,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );

    // Start 3-second countdown to dashboard
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        context.go(AppRoutes.dashboard);
      } else {
        setState(() {
          _secondsRemaining--;
        });
      }
    });
  }


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final displayName = _nicknameCtrl.text.trim().isNotEmpty
        ? _nicknameCtrl.text.trim()
        : _fullNameCtrl.text.trim();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              GlassConstants.neonViolet.withValues(alpha: 0.08),
              GlassConstants.neonCyan.withValues(alpha: 0.04),
              theme.scaffoldBackgroundColor,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header Logo
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: GlassConstants.cyanGradient,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: GlassConstants.accentShadow,
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Z',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Progress Dots (10 Steps: 0 to 9)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(10, (i) {
                      final isActive = i == _step;
                      final isCompleted = i < _step;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: isActive ? 26 : 8,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isActive
                              ? GlassConstants.neonViolet
                              : (isCompleted
                                  ? GlassConstants.neonCyan
                                  : (isDark ? const Color(0xFF222222) : GlassConstants.borderMedium)),
                          borderRadius: GlassConstants.pillRadius,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),

                  // Step Content PageView
                  SizedBox(
                    height: 460,
                    child: PageView(
                      controller: _pageCtrl,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        // Screen 0: Full Name (Mandatory, no skip)
                        _StepCard(
                          icon: Icons.person_rounded,
                          iconColor: GlassConstants.neonViolet,
                          title: 'What is your Full Name?',
                          subtitle: 'Please provide your full legal or professional name.',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _fullNameCtrl,
                                autofocus: true,
                                textCapitalization: TextCapitalization.words,
                                onSubmitted: (_) => _next(),
                                decoration: const InputDecoration(
                                  labelText: 'Full Name *',
                                  hintText: 'e.g. Huzaifa Tariq',
                                  prefixIcon: Icon(Icons.badge_rounded),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1B1D36) : GlassConstants.violetFill,
                                  borderRadius: GlassConstants.smallRadius,
                                  border: Border.all(
                                    color: GlassConstants.neonViolet.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.info_outline_rounded, size: 16, color: GlassConstants.neonViolet),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Full Name is required for your official system profile.',
                                        style: TextStyle(fontSize: 11, color: GlassConstants.textMuted),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Screen 1: Nick Name (What to call you - Mandatory, no skip)
                        _StepCard(
                          icon: Icons.alternate_email_rounded,
                          iconColor: GlassConstants.neonCyan,
                          title: 'What should ZARI call you?',
                          subtitle: 'Your preferred nickname or first name for conversational responses.',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _nicknameCtrl,
                                autofocus: true,
                                textCapitalization: TextCapitalization.words,
                                onSubmitted: (_) => _next(),
                                decoration: const InputDecoration(
                                  labelText: 'Nickname / What to call you *',
                                  hintText: 'e.g. Huzaifa',
                                  prefixIcon: Icon(Icons.face_rounded),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF142438) : GlassConstants.cyanFill,
                                  borderRadius: GlassConstants.smallRadius,
                                  border: Border.all(
                                    color: GlassConstants.neonCyan.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.tips_and_updates_rounded, size: 16, color: GlassConstants.neonCyan),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'ZARI will use this name in dashboard greetings and telemetry summaries.',
                                        style: TextStyle(fontSize: 11, color: GlassConstants.textMuted),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Screen 2: Profile Picture (Upload / Camera, CAN BE SKIPPED)
                        _PhotoStep(
                          photoPath: _photoPath,
                          name: displayName,
                          onPick: _pickPhoto,
                        ),

                        // Screen 3: Age (Numeric, Mandatory, no skip)
                        _StepCard(
                          icon: Icons.cake_rounded,
                          iconColor: GlassConstants.neonPink,
                          title: 'How old are you?',
                          subtitle: 'Your age helps tailor cognitive workload rhythms & scheduler routines.',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _ageCtrl,
                                autofocus: true,
                                keyboardType: TextInputType.number,
                                onSubmitted: (_) => _next(),
                                decoration: const InputDecoration(
                                  labelText: 'Age (in years) *',
                                  hintText: 'e.g. 22',
                                  prefixIcon: Icon(Icons.numbers_rounded),
                                  suffixText: 'years old',
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF28182D) : GlassConstants.neonPink.withValues(alpha: 0.1),
                                  borderRadius: GlassConstants.smallRadius,
                                  border: Border.all(
                                    color: GlassConstants.neonPink.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.shield_outlined, size: 16, color: GlassConstants.neonPink),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Age is stored locally and used exclusively for personalized scheduling.',
                                        style: TextStyle(fontSize: 11, color: GlassConstants.textMuted),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Screen 4: Profile Type (user class, presets the engine settings)
                        _StepCard(
                          icon: Icons.tune_rounded,
                          iconColor: GlassConstants.neonCyan,
                          title: 'Select Your Profile Type',
                          subtitle: 'Sets how ZARI pre-loads. Change it anytime in Settings.',
                          child: Column(children: [
                            for (final c in UserClass.values)
                              _UserClassCard(
                                userClass: c,
                                selected: _userClass == c,
                                onTap: () => setState(() => _userClass = c),
                              ),
                          ]),
                        ),

                        // Screen 5: Permission 1 - Location Access
                        _SinglePermissionStep(
                          permissionNumber: 1,
                          totalPermissions: 4,
                          icon: Icons.location_on_rounded,
                          iconColor: GlassConstants.neonCyan,
                          title: 'Location Awareness',
                          subtitle: 'Environmental context & work location detection',
                          description:
                              'Allows ZARI to determine whether you are at home, in the office, or travelling. This enables intelligent power profile switching and location-based workload anticipation.',
                          bulletPoints: const [
                            'Detects Home vs Office network environment',
                            'Optimizes power plan based on commute status',
                            'Zero cloud tracking; telemetry processed on-device',
                          ],
                          value: _permLocation,
                          onChanged: (v) => setState(() => _permLocation = v),
                        ),

                        // Screen 6: Permission 2 - Background Data Collector
                        _SinglePermissionStep(
                          permissionNumber: 2,
                          totalPermissions: 4,
                          icon: Icons.analytics_rounded,
                          iconColor: GlassConstants.neonViolet,
                          title: 'Background Data Collector',
                          subtitle: 'Real-time CPU, RAM, & battery health metrics',
                          description:
                              'Enables ZARI to monitor hardware telemetry in the background. Continuous hardware telemetry feeds the AI prediction engine to detect memory leaks and resource spikes.',
                          bulletPoints: const [
                            'Monitors CPU, RAM, and battery levels in real-time',
                            'Trains machine learning model on usage patterns',
                            'Prevents system freezes with proactive warnings',
                          ],
                          value: _permDataCollector,
                          onChanged: (v) => setState(() => _permDataCollector = v),
                        ),

                        // Screen 7: Permission 3 - System Notifications
                        _SinglePermissionStep(
                          permissionNumber: 3,
                          totalPermissions: 4,
                          icon: Icons.notifications_active_rounded,
                          iconColor: GlassConstants.neonAmber,
                          title: 'System Notifications',
                          subtitle: 'Real-time AI predictions & memory safety alerts',
                          description:
                              'Allows ZARI to send critical toast notifications when high-confidence predictions are ready or when background processes consume dangerous amounts of RAM.',
                          bulletPoints: const [
                            'Instant suggestions for pre-loading frequent apps',
                            'Immediate alerts for dangerous memory leaks',
                            'Customizable alert thresholds in Settings',
                          ],
                          value: _permNotifications,
                          onChanged: (v) => setState(() => _permNotifications = v),
                        ),

                        // Screen 8: Permission 4 - Reading Process Data
                        _SinglePermissionStep(
                          permissionNumber: 4,
                          totalPermissions: 4,
                          icon: Icons.remove_red_eye_rounded,
                          iconColor: GlassConstants.neonGreen,
                          title: 'Reading Process Data',
                          subtitle: 'Active window & foreground application tracking',
                          description:
                              'Grants ZARI permission to observe which application is currently in the foreground. This provides the temporal context needed to predict your next task seamlessly.',
                          bulletPoints: const [
                            'Tracks foreground application transitions',
                            'Normalizes process names for ML intelligence',
                            'Never reads keystrokes, passwords, or personal files',
                          ],
                          value: _permReadingData,
                          onChanged: (v) => setState(() => _permReadingData = v),
                        ),

                        // Screen 9: Welcome Screen & 3-Second Auto-Redirect
                        _WelcomeStep(
                          nickname: _nicknameCtrl.text.trim().isNotEmpty
                              ? _nicknameCtrl.text.trim()
                              : _fullNameCtrl.text.trim(),
                          fullName: _fullNameCtrl.text.trim(),
                          secondsRemaining: _secondsRemaining,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Bottom Controls (Shown on screens 0-8; screen 9 has its own countdown)
                  if (_step < 9)
                    Row(
                      children: [
                        if (_step > 0)
                          TextButton.icon(
                            onPressed: _back,
                            icon: const Icon(Icons.arrow_back_rounded, size: 16),
                            label: const Text('BACK'),
                          ),
                        const Spacer(),

                        // Optional "SKIP" button on Step 2 (Avatar)
                        if (_step == 2)
                          TextButton(
                            onPressed: _skipPhoto,
                            child: const Text('SKIP FOR NOW', style: TextStyle(color: GlassConstants.textMuted)),
                          ),
                        if (_step == 2) const SizedBox(width: 8),

                        ElevatedButton.icon(
                          onPressed: _next,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _step >= 5 ? GlassConstants.neonGreen : GlassConstants.neonViolet,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 13),
                          ),
                          icon: Icon(
                            _step == 8 ? Icons.check_circle_rounded : Icons.arrow_forward_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _step == 8 ? 'FINISH & CONTINUE →' : (_step >= 5 ? 'ALLOW & NEXT →' : 'NEXT →'),
                            style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Generic Step Card Container ──────────────────────────────
class _StepCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final Widget child;
  final Color iconColor;

  const _StepCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.iconColor = GlassConstants.neonViolet,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GlassCard(
      padding: const EdgeInsets.all(26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: iconColor.withValues(alpha: 0.3)),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 26, color: iconColor),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}

// ── Profile type card (Step 4) ────────────────────────────────
class _UserClassCard extends StatelessWidget {
  final UserClass userClass;
  final bool selected;
  final VoidCallback onTap;
  const _UserClassCard({required this.userClass, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const accent = GlassConstants.neonCyan;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? accent.withValues(alpha: 0.10) : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: GlassConstants.smallRadius,
            side: BorderSide(color: selected ? accent : GlassConstants.borderWeak, width: selected ? 1.5 : 1),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: GlassConstants.smallRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(children: [
                Icon(userClass.icon, size: 22, color: selected ? accent : GlassConstants.textMuted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(userClass.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    Text(userClass.description,
                        style: const TextStyle(fontSize: 10.5, height: 1.25, color: GlassConstants.textMuted)),
                  ]),
                ),
                Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    size: 18, color: selected ? accent : GlassConstants.textMuted),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Photo Step (Can be skipped) ───────────────────────────────
class _PhotoStep extends StatelessWidget {
  final String? photoPath;
  final String  name;
  final VoidCallback onPick;

  const _PhotoStep({
    required this.photoPath,
    required this.name,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _StepCard(
      icon: Icons.photo_camera_rounded,
      iconColor: GlassConstants.neonViolet,
      title: 'Add a Profile Photo',
      subtitle: 'Upload a picture from your PC or snap a photo with your camera. (Optional)',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onPick,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                photoPath != null && photoPath!.isNotEmpty && File(photoPath!).existsSync()
                    ? CircleAvatar(
                        radius: 46,
                        backgroundImage: FileImage(File(photoPath!)),
                      )
                    : CircleAvatar(
                        radius: 46,
                        backgroundColor: GlassConstants.neonViolet.withValues(alpha: 0.15),
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : 'Z',
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            color: GlassConstants.neonViolet,
                          ),
                        ),
                      ),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: GlassConstants.neonViolet,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? const Color(0xFF0D0D0D) : Colors.white,
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.add_photo_alternate_rounded, size: 16),
            label: Text(photoPath == null ? 'UPLOAD OR OPEN CAMERA' : 'CHANGE PHOTO'),
            style: ElevatedButton.styleFrom(
              backgroundColor: GlassConstants.neonViolet.withValues(alpha: 0.15),
              foregroundColor: GlassConstants.neonViolet,
              elevation: 0,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'You can choose to upload now or skip to proceed.',
            style: TextStyle(fontSize: 11, color: GlassConstants.textMuted),
          ),
        ],
      ),
    );
  }
}

// ── Dedicated Single Permission Step ───────────────────────────
class _SinglePermissionStep extends StatelessWidget {
  final int permissionNumber;
  final int totalPermissions;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String description;
  final List<String> bulletPoints;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SinglePermissionStep({
    required this.permissionNumber,
    required this.totalPermissions,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.bulletPoints,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(color: iconColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  'PERMISSION $permissionNumber OF $totalPermissions',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: iconColor,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value ? 'ALLOWED' : 'DISABLED',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: value ? iconColor : GlassConstants.textMuted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch(
                    value: value,
                    activeThumbColor: iconColor,
                    onChanged: onChanged,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Big Glowing Icon
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: iconColor.withValues(alpha: 0.35)),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 30, color: iconColor),
          ),
          const SizedBox(height: 12),

          // Title & Subtitle
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),

          // Description Card with Bullets
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF16192E) : Colors.black.withValues(alpha: 0.03),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(
                color: value ? iconColor.withValues(alpha: 0.25) : GlassConstants.borderWeak,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description,
                  style: const TextStyle(fontSize: 11, height: 1.4),
                ),
                const SizedBox(height: 10),
                ...bulletPoints.map(
                  (b) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check_circle_rounded, size: 13, color: iconColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            b,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: GlassConstants.textMuted,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Welcome Step & 3-Second Auto-Redirect ─────────────────────
class _WelcomeStep extends StatelessWidget {
  final String nickname;
  final String fullName;
  final int secondsRemaining;

  const _WelcomeStep({
    required this.nickname,
    required this.fullName,
    required this.secondsRemaining,
  });

  @override
  Widget build(BuildContext context) {
    final name = nickname.isNotEmpty ? nickname : (fullName.isNotEmpty ? fullName : 'User');

    return _StepCard(
      icon: Icons.celebration_rounded,
      iconColor: GlassConstants.neonGreen,
      title: 'Welcome to Z.A.R.I., $name!',
      subtitle: 'Your personalized AI desktop intelligence workspace is ready.',
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GlassConstants.greenFill,
              borderRadius: GlassConstants.defaultRadius,
              border: Border.all(color: GlassConstants.borderSuccess),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, size: 20, color: GlassConstants.neonGreen),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'AI Engine & Context Guard Online',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: GlassConstants.neonGreen,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'System configured for $fullName ($name). Machine learning telemetry activated.',
                        style: const TextStyle(
                          fontSize: 10,
                          color: GlassConstants.neonGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Countdown Progress & Auto Redirect Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              color: GlassConstants.neonCyan.withValues(alpha: 0.08),
              borderRadius: GlassConstants.defaultRadius,
              border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.25)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: GlassConstants.neonCyan,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Redirecting to Dashboard in $secondsRemaining second${secondsRemaining == 1 ? '' : 's'}...',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: GlassConstants.neonCyan,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: GlassConstants.pillRadius,
                  child: LinearProgressIndicator(
                    value: ((3 - secondsRemaining) / 3.0).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: GlassConstants.borderWeak,
                    valueColor: const AlwaysStoppedAnimation<Color>(GlassConstants.neonCyan),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
