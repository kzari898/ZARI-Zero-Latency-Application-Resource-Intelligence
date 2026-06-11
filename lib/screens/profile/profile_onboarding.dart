// ============================================================
//  screens/profile/profile_onboarding.dart
//  4-step onboarding after account creation.
// ============================================================
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/profile_service.dart';

class ProfileOnboardingScreen extends ConsumerStatefulWidget {
  const ProfileOnboardingScreen({super.key});
  @override
  ConsumerState<ProfileOnboardingScreen> createState() =>
      _ProfileOnboardingScreenState();
}

class _ProfileOnboardingScreenState
    extends ConsumerState<ProfileOnboardingScreen>
    with TickerProviderStateMixin {
  final _pageCtrl = PageController();
  int _step = 0;
  final _nameCtrl = TextEditingController();
  final _ageCtrl  = TextEditingController();
  String? _photoPath;

  @override
  void dispose() {
    _pageCtrl.dispose();
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    super.dispose();
  }

  void _next() async {
    if (_step == 0) {
      if (_nameCtrl.text.trim().length < 3) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Name must be at least 3 characters.', style: TextStyle(color: Colors.white)),
              backgroundColor: GlassConstants.neonRed.withValues(alpha: 0.8),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
    }
    if (_step == 3) { await _finish(); return; }
    setState(() => _step++);
    _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
  }

  void _back() {
    if (_step == 0) return;
    setState(() => _step--);
    _pageCtrl.previousPage(
        duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
  }

  Future<void> _pickPhoto() async {
    // Temporarily bypassing FilePicker due to compilation issues.
    // final result = await FilePicker.platform
    //     .pickFiles(type: FileType.image, allowMultiple: false);
    // if (result?.files.single.path != null) {
    //   setState(() => _photoPath = result!.files.single.path);
    // }
  }

  Future<void> _finish() async {
    await ref.read(profileServiceProvider.notifier).save(
      name: _nameCtrl.text.trim(),
      age:  int.tryParse(_ageCtrl.text.trim()),
      photoPath: _photoPath,
      onboarded: true,
    );
    if (mounted) context.go(AppRoutes.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GlassConstants.scaffoldBg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Logo
                Container(
                  width: 56, height: 56,
                  decoration: BoxDecoration(
                    gradient: GlassConstants.cyanGradient,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: GlassConstants.accentShadow,
                  ),
                  alignment: Alignment.center,
                  child: const Text('Z',
                      style: TextStyle(fontFamily: 'JetBrainsMono',
                          fontSize: 30, fontWeight: FontWeight.w800,
                          color: Colors.white)),
                ),
                const SizedBox(height: 24),
                // Progress dots
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _step ? 28 : 10, height: 10,
                    decoration: BoxDecoration(
                      color: i == _step
                          ? GlassConstants.neonViolet
                          : GlassConstants.borderMedium,
                      borderRadius: GlassConstants.pillRadius,
                    ),
                  )),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 360,
                  child: PageView(
                    controller: _pageCtrl,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _StepCard(
                        icon: Icons.badge_rounded,
                        title: 'What should we call you?',
                        subtitle: 'Your name shown across ZARI.',
                        child: TextField(
                          controller: _nameCtrl, autofocus: true,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Display name',
                            prefixIcon: Icon(Icons.person_rounded),
                          ),
                        ),
                      ),
                      _StepCard(
                        icon: Icons.cake_rounded,
                        title: 'How old are you?',
                        subtitle: 'Age helps personalise your experience.',
                        child: TextField(
                          controller: _ageCtrl, autofocus: true,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Age',
                            prefixIcon: Icon(Icons.numbers_rounded),
                            suffixText: 'years',
                          ),
                        ),
                      ),
                      _PhotoStep(
                        photoPath: _photoPath, name: _nameCtrl.text,
                        onPick: _pickPhoto,
                      ),
                      _WelcomeStep(
                        name: _nameCtrl.text, photoPath: _photoPath,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (_step > 0)
                      TextButton(onPressed: _back,
                          child: const Text('← Back')),
                    const Spacer(),
                    if (_step == 1 || _step == 2)
                      TextButton(
                        onPressed: _next,
                        child: const Text('Skip for now', style: TextStyle(color: GlassConstants.textMuted)),
                      ),
                    if (_step == 1 || _step == 2)
                      const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _next,
                      child: Text(_step == 3 ? 'START →' : 'NEXT →'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final Widget child;
  final Color iconColor;
  const _StepCard({required this.icon, required this.title,
    required this.subtitle, required this.child,
    this.iconColor = GlassConstants.neonViolet});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: GlassConstants.borderWeak, width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 52, height: 52,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 26, color: iconColor),
        ),
        const SizedBox(height: 14),
        Text(title,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(subtitle, style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center),
        const SizedBox(height: 20),
        child,
      ]),
    );
  }
}

class _PhotoStep extends StatelessWidget {
  final String? photoPath;
  final String  name;
  final VoidCallback onPick;
  const _PhotoStep({required this.photoPath, required this.name,
    required this.onPick});

  @override
  Widget build(BuildContext context) {
    return _StepCard(
      icon: Icons.photo_camera_rounded, title: 'Add a profile photo',
      subtitle: 'Optional — pick any image from your computer.',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          onTap: onPick,
          child: Stack(alignment: Alignment.bottomRight, children: [
            photoPath != null
                ? CircleAvatar(radius: 46,
                    backgroundImage: FileImage(File(photoPath!)))
                : CircleAvatar(radius: 46,
                    backgroundColor: GlassConstants.neonViolet.withValues(alpha: 0.12),
                    child: const Icon(Icons.person_rounded, size: 44,
                        color: GlassConstants.neonViolet)),
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: GlassConstants.neonViolet, shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.add_a_photo_rounded,
                  size: 12, color: Colors.white),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.folder_open_rounded, size: 16),
          label: Text(photoPath == null ? 'Choose Photo' : 'Change Photo'),
        ),
      ]),
    );
  }
}

class _WelcomeStep extends StatelessWidget {
  final String name; final String? photoPath;
  const _WelcomeStep({required this.name, this.photoPath});

  @override
  Widget build(BuildContext context) {
    return _StepCard(
      icon: Icons.celebration_rounded, iconColor: GlassConstants.neonGreen,
      title: "You're all set${name.isEmpty ? '' : ', $name'}!",
      subtitle: 'Welcome to ZARI. Tap START to enter.',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: GlassConstants.greenFill,
          borderRadius: GlassConstants.defaultRadius,
          border: Border.all(color: GlassConstants.borderSuccess),
        ),
        child: const Row(children: [
          Icon(Icons.auto_awesome_rounded, size: 16, color: GlassConstants.neonGreen),
          SizedBox(width: 10),
          Expanded(child: Text('AI engine, safety guard & RAM monitor ready!',
            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10,
                color: GlassConstants.neonGreen))),
        ]),
      ),
    );
  }
}
