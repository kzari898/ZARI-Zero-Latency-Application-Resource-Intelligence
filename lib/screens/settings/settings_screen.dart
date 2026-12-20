// ============================================================
//  screens/settings/settings_screen.dart
//  Module 8 – Comprehensive Z.A.R.I. Settings & Engine Control
//  Organized into 8 Modular Telemetry & Configuration Sections.
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/app_name_matcher.dart';
import '../../services/app_prefs_service.dart';
import '../../services/firebase_service.dart';
import '../../services/green_mode_service.dart';
import '../../models/user_class.dart';
import '../../services/profile_backup_service.dart';
import '../../services/profile_service.dart';
import '../../services/sqlite_service.dart';
import '../../services/system_monitor.dart';
import '../../services/theme_service.dart';
import '../../services/zari_data_dir.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';
import '../../core/motion/motion.dart';

/// Plain-language reason a "Train now" run failed, from its exit code and full output.
String trainFailReason(int exitCode, String output) {
  // 9009 = cmd "not recognized"; the Microsoft Store stub prints "Python was not found".
  if (exitCode == 9009 || output.contains('Python was not found') || output.contains('is not recognized')) {
    return 'Python 3 is not installed on this PC (training needs it).';
  }
  final missing = RegExp(r"No module named '([\w.]+)'").firstMatch(output);
  if (missing != null) {
    return "Python package '${missing.group(1)}' is missing. Run: pip install numpy pandas scikit-learn tensorflow.";
  }
  final lines = output.split('\n').map((l) => l.trim());
  final err = lines.firstWhere((l) => l.startsWith('[ERROR]'),
      orElse: () => lines.lastWhere((l) => l.startsWith('[WARNING]'), orElse: () => ''));
  return err.isNotEmpty ? '${err.replaceFirst(RegExp(r'^\[\w+\]\s*'), '')} (exit $exitCode).' : 'exit $exitCode.';
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isExporting = false;
  bool _isClearing  = false;
  bool _isTraining  = false;
  String _trainStatus = '';

  // ── Export Context Data ──────────────────────────────────────
  Future<void> _exportData() async {
    final uid = ref.read(firebaseServiceProvider).currentUser?.uid ?? 'local_user';
    setState(() => _isExporting = true);
    try {
      final db = DatabaseHelper.instance;
      final data = await db.exportUserData(uid);
      final jsonStr = const JsonEncoder.withIndent('  ').convert(data);

      String? outputPath;
      if (Platform.isWindows) {
        outputPath = await FilePicker.saveFile(
          dialogTitle: 'Export ZARI Context & Telemetry Data',
          fileName: 'zari_telemetry_export_${DateTime.now().millisecondsSinceEpoch}.json',
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
      }

      if (outputPath != null) {
        final f = File(outputPath);
        await f.writeAsString(jsonStr);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✅ Data exported successfully to $outputPath'),
              backgroundColor: GlassConstants.neonGreen,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Export failed: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  // ── Train Model Now ──────────────────────────────────────────
  Future<void> _trainNow(AppPrefs prefs) async {
    if (_isTraining) return;
    setState(() {
      _isTraining  = true;
      _trainStatus = 'Starting training pipeline...';
    });

    try {
      // Installed copy first (<install>\app\code.exe -> <install>\scripts), whatever the working folder;
      // then the repo layouts relative to the working folder.
      final candidates = [
        '${File(Platform.resolvedExecutable).parent.parent.path}\\scripts\\auto_retrain_service.py',
        'scripts\\auto_retrain_service.py',
        '..\\..\\..\\scripts\\auto_retrain_service.py',
        '..\\scripts\\auto_retrain_service.py',
      ];

      String? scriptPath;
      for (final c in candidates) {
        final f = File(c);
        if (await f.exists()) { scriptPath = f.absolute.path; break; }
      }

      if (scriptPath == null) {
        setState(() {
          _isTraining  = false;
          _trainStatus = 'Error: auto_retrain_service.py not found.';
        });
        return;
      }

      // Installed copy (<install>\scripts\..): the engine loads models from <install>\engine\models.
      final engineModels = Directory('${File(scriptPath).parent.parent.path}\\engine\\models');
      final args = [
        scriptPath,
        if (prefs.modelSource == 'personal') '--no-multiuser',
        if (await engineModels.exists()) ...['--model-dir', engineModels.path],
      ];
      final proc  = await Process.start('python', args, runInShell: true);
      if (mounted) setState(() => _trainStatus = 'Training in progress...');

      // Keep everything (stderr holds Python's own errors) for the log; show stdout live.
      final output = StringBuffer();
      final outDone = proc.stdout.transform(const SystemEncoding().decoder).transform(const LineSplitter()).listen((line) {
        output.writeln(line);
        final t = line.trim();
        if (t.isNotEmpty && mounted) {
          setState(() => _trainStatus = t.length > 90 ? '${t.substring(0, 90)}…' : t);
        }
      }).asFuture<void>();
      final errDone = proc.stderr.transform(const SystemEncoding().decoder).listen(output.write).asFuture<void>();

      final exitCode = await proc.exitCode;
      await Future.wait([outDone, errDone]);
      final logFile = await zariDataFile('training_log.txt');
      await logFile.parent.create(recursive: true);
      await logFile.writeAsString('${DateTime.now()}  python ${args.join(' ')}\nexit $exitCode\n\n$output');
      if (mounted) {
        setState(() {
          _isTraining  = false;
          _trainStatus = exitCode == 0
              ? 'Training complete! Model updated.'
              : 'Training failed: ${trainFailReason(exitCode, output.toString())} Full log: ${logFile.path}';
        });
        await ref.read(appPrefsProvider.notifier).refreshModelInfo();
      }
    } catch (e) {
      if (mounted) setState(() { _isTraining = false; _trainStatus = 'Error: $e'; });
    }
  }

  // ── Clear Context History Dialog ─────────────────────────────
  Future<void> _confirmClearContext() async {
    final uid = ref.read(firebaseServiceProvider).currentUser?.uid ?? 'local_user';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0D0D0D),
        shape: RoundedRectangleBorder(
          borderRadius: GlassConstants.largeRadius,
          side: const BorderSide(color: GlassConstants.neonAmber, width: 1.5),
        ),
        title: const Row(
          children: [
            Icon(Icons.cleaning_services_rounded, color: GlassConstants.neonAmber),
            SizedBox(width: 10),
            Text('Clear Context History?', style: TextStyle(color: Colors.white, fontSize: 16)),
          ],
        ),
        content: const Text(
          'This will purge all local behavioral logs and context snapshot telemetry. Your trained model and app settings will remain intact.',
          style: TextStyle(color: Color(0xFFB5B5B5), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: GlassConstants.neonAmber),
            child: const Text('PURGE CONTEXT LOGS', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isClearing = true);
      await DatabaseHelper.instance.clearContextHistory(uid);
      if (mounted) {
        setState(() => _isClearing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🧹 Local context history purged successfully.'),
            backgroundColor: GlassConstants.neonAmber,
          ),
        );
      }
    }
  }

  // ── Clear All Data (Danger Zone) ─────────────────────────────
  Future<void> _confirmClearAllData() async {
    final uid = ref.read(firebaseServiceProvider).currentUser?.uid ?? 'local_user';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0D0D0D),
        shape: RoundedRectangleBorder(
          borderRadius: GlassConstants.largeRadius,
          side: const BorderSide(color: GlassConstants.neonRed, width: 1.5),
        ),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: GlassConstants.neonRed),
            SizedBox(width: 10),
            Text('Reset All Local Data?', style: TextStyle(color: Colors.white, fontSize: 16)),
          ],
        ),
        content: const Text(
          'WARNING: This action will permanently erase all behavioral logs, context vectors, and inference history on this computer.',
          style: TextStyle(color: Color(0xFFB5B5B5), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: GlassConstants.neonRed),
            child: const Text('DELETE EVERYTHING', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isClearing = true);
      await DatabaseHelper.instance.clearAllUserData(uid);
      if (mounted) {
        setState(() => _isClearing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ All user data has been reset.'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    }
  }

  // ── Add App Dialog ───────────────────────────────────────────
  Future<void> _showAddAppDialog(bool isBlacklist) async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0D0D0D),
        shape: RoundedRectangleBorder(
          borderRadius: GlassConstants.largeRadius,
          side: BorderSide(
            color: isBlacklist ? GlassConstants.neonRed : GlassConstants.neonCyan,
            width: 1.5,
          ),
        ),
        title: Text(
          isBlacklist ? 'Add Blacklisted App' : 'Add Pinned App',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isBlacklist ? 'e.g. Spotify.exe or Steam' : 'e.g. Code.exe or Chrome',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: isBlacklist ? GlassConstants.neonRed : GlassConstants.neonCyan,
            ),
            child: const Text('ADD', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      if (isBlacklist) {
        await ref.read(appPrefsProvider.notifier).addBlacklisted(result);
      } else {
        await ref.read(appPrefsProvider.notifier).addPinned(result);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme      = Theme.of(context);
    final isGreenOn  = ref.watch(greenModeProvider);
    final greenSecs  = ref.watch(greenIntervalProvider);
    final themeMode  = ref.watch(themeModeProvider).value ?? ThemeMode.light;
    final isDark     = themeMode == ThemeMode.dark;

    final prefsState = ref.watch(appPrefsProvider);
    final prefs      = prefsState.value ?? const AppPrefs();
    final modelInfo  = prefs.modelInfo;

    final g = pageGutter(context);
    final body = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(g, 10, g, g + 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            eyebrow: 'Account',
            title: 'Settings',
            subtitle: 'Prediction engine, Green Mode, privacy and integrations. Changes save as you make them.',
          ),
          const SizedBox(height: 24),

          // ── 1. AI Model Intelligence (Header Card) ─────────
          _ModelInfoCard(modelInfo: modelInfo, slots: prefs.maxPreloadApps),
          const SizedBox(height: kSectionGap),

          // ── 1b. AI Model Training Controls ─────────────────
          _SectionWrapper(
            title: 'AI MODEL TRAINING',
            icon: Icons.model_training_rounded,
            iconColor: GlassConstants.neonViolet,
            children: [
              _SettingRow(
                icon: Icons.autorenew_rounded,
                label: 'Auto-Retrain Model',
                subtitle: 'Automatically retrain after 500 new snapshots or weekly schedule',
                value: prefs.autoRetrainEnabled,
                onChanged: (v) => ref.read(appPrefsProvider.notifier)
                    .updateSetting(autoRetrainEnabled: v),
              ),
              const Divider(height: 20),
              _ControlRow(
                icon: Icons.schedule_rounded,
                label: 'Retrain Frequency',
                subtitle: 'How often to auto-retrain the model',
                color: GlassConstants.neonCyan,
                trailing: DropdownButton<int>(
                  value: prefs.retrainFrequencyDays,
                  underline: const SizedBox.shrink(),
                  dropdownColor: const Color(0xFF151515),
                  style: const TextStyle(
                    fontSize: 12,
                    color: GlassConstants.neonCyan,
                    fontWeight: FontWeight.w700,
                  ),
                  items: const [
                    DropdownMenuItem(value: 7,  child: Text('7 days')),
                    DropdownMenuItem(value: 14, child: Text('14 days')),
                    DropdownMenuItem(value: 30, child: Text('30 days')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      ref.read(appPrefsProvider.notifier)
                          .updateSetting(retrainFrequencyDays: v);
                    }
                  },
                ),
              ),
              const Divider(height: 20),
              _ControlRow(
                icon: Icons.source_rounded,
                label: 'Training Data Source',
                subtitle: 'Personal: uses only your data (90%+ accuracy). Hybrid: multi-user baseline.',
                color: GlassConstants.neonViolet,
                trailing: DropdownButton<String>(
                  value: prefs.modelSource,
                  underline: const SizedBox.shrink(),
                  dropdownColor: const Color(0xFF151515),
                  style: const TextStyle(
                    fontSize: 12,
                    color: GlassConstants.neonCyan,
                    fontWeight: FontWeight.w700,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'personal', child: Text('Personal')),
                    DropdownMenuItem(value: 'hybrid',   child: Text('Hybrid')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      ref.read(appPrefsProvider.notifier)
                          .updateSetting(modelSource: v);
                    }
                  },
                ),
              ),
              const Divider(height: 20),
              // Train Now button + status line
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: GlassConstants.neonViolet.withValues(alpha: 0.85),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: GlassConstants.smallRadius,
                          ),
                        ),
                        onPressed: _isTraining ? null : () => _trainNow(prefs),
                        icon: _isTraining
                            ? const SizedBox(
                                width: 16, height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded, size: 20),
                        label: Text(
                          _isTraining ? 'TRAINING...' : 'TRAIN MODEL NOW',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (_trainStatus.isNotEmpty) ...
                    [
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D0D0D),
                          borderRadius: GlassConstants.smallRadius,
                          border: Border.all(
                            color: _trainStatus.startsWith('Training complete')
                                ? GlassConstants.neonGreen.withValues(alpha: 0.4)
                                : _trainStatus.startsWith('Error') || _trainStatus.startsWith('Training failed')
                                    ? Colors.red.withValues(alpha: 0.4)
                                    : GlassConstants.neonViolet.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _trainStatus.startsWith('Training complete')
                                  ? Icons.check_circle_outline_rounded
                                  : _trainStatus.startsWith('Error') || _trainStatus.startsWith('Training failed')
                                      ? Icons.error_outline_rounded
                                      : Icons.terminal_rounded,
                              size: 14,
                              color: _trainStatus.startsWith('Training complete')
                                  ? GlassConstants.neonGreen
                                  : _trainStatus.startsWith('Error') || _trainStatus.startsWith('Training failed')
                                      ? Colors.redAccent
                                      : GlassConstants.neonViolet,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _trainStatus,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF9B9ECF),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 2. General Settings ────────────────────────────
          _SectionWrapper(
            title: 'GENERAL SETTINGS',
            icon: Icons.settings_rounded,
            iconColor: GlassConstants.neonCyan,
            children: [
              _ControlRow(
                icon: Icons.badge_outlined,
                label: 'User Profile Class',
                subtitle: 'Picking one re-applies its pre-loading presets; you can still change each setting below',
                color: GlassConstants.neonCyan,
                trailing: DropdownButton<UserClass>(
                  value: ref.watch(profileServiceProvider).value?.userClass ?? UserClass.parse(prefs.userRole),
                  dropdownColor: isDark ? const Color(0xFF171717) : Colors.white,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final c in UserClass.values) DropdownMenuItem(value: c, child: Text(c.title)),
                  ],
                  onChanged: (c) async {
                    if (c == null) return;
                    await ref.read(profileServiceProvider.notifier).setUserClass(c);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${c.title} presets applied')),
                      );
                    }
                  },
                ),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.power_settings_new_rounded,
                label: 'Start With Windows',
                subtitle: 'Launch ZARI background agent automatically at boot',
                value: prefs.startWithWindows,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(startWithWindows: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.hide_source_rounded,
                label: 'Run in Background',
                subtitle: 'Minimize to system tray instead of exiting on window close',
                value: prefs.runInBackground,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(runInBackground: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.cloud_sync_rounded,
                label: 'Auto Cloud Sync',
                subtitle: 'Periodically sync context logs to your own Firebase account (owner-only access)',
                value: prefs.autoCloudSync,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(autoCloudSync: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.dark_mode_rounded,
                label: 'Dark Theme',
                subtitle: isDark ? 'Glass Cyber Dark theme active' : 'Clean Light theme active',
                accentColor: GlassConstants.neonViolet,
                value: isDark,
                onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 3. Account Security & Password Management ───────
          const _AccountSecurityLauncherCard(),
          const SizedBox(height: 20),

          // ── 4. Prediction Engine Controls ──────────────────
          _SectionWrapper(
            title: 'PREDICTION ENGINE CONTROLS',
            icon: Icons.psychology_rounded,
            iconColor: GlassConstants.neonViolet,
            children: [
              _SettingRow(
                icon: Icons.smart_toy_rounded,
                label: 'Enable Prediction Engine',
                subtitle: 'Run real-time on-device machine learning inference',
                accentColor: GlassConstants.neonViolet,
                value: prefs.predictionEngineEnabled,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(predictionEngineEnabled: v),
              ),
              const Divider(height: 20),

              // Prediction Frequency Selector
              _ControlRow(
                icon: Icons.timer_rounded,
                label: 'Prediction Polling Frequency',
                subtitle: 'Interval for gathering context vector and running TFLite model',
                color: GlassConstants.neonViolet,
                trailing: DropdownButton<String>(
                  value: prefs.predictionFrequency,
                  dropdownColor: isDark ? const Color(0xFF171717) : Colors.white,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 'high', child: Text('Aggressive (3s)')),
                    DropdownMenuItem(value: 'balanced', child: Text('Balanced (5s)')),
                    DropdownMenuItem(value: 'low', child: Text('Conservative (15s)')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      ref.read(appPrefsProvider.notifier).updateSetting(predictionFrequency: v);
                    }
                  },
                ),
              ),
              const Divider(height: 20),

              // Prediction mode: one of two (Smart = warm from the minimum chance, Strict = SDS LI-2)
              _ControlRow(
                icon: Icons.alt_route_rounded,
                label: 'Prediction Mode',
                subtitle: prefs.predictionMode == 'strict'
                    ? 'Strict: only apps at or above the confidence bar are warmed and announced. Saves RAM, fewer apps ready.'
                    : 'Smart: warms your top apps from the minimum chance up; apps above the confidence bar are announced at once.',
                color: GlassConstants.neonViolet,
                trailing: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'smart', label: Text('Smart')),
                    ButtonSegment(value: 'strict', label: Text('Strict')),
                  ],
                  selected: {prefs.predictionMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) =>
                      ref.read(appPrefsProvider.notifier).updateSetting(predictionMode: s.first),
                ),
              ),
              const Divider(height: 20),

              // Confidence bar (used by both modes)
              _SliderRow(
                icon: Icons.tune_rounded,
                label: 'Confidence Bar',
                subtitle: prefs.predictionMode == 'strict'
                    ? 'Apps below this are ignored. Model score, not a true chance: it reads higher than reality'
                    : 'Apps at least this likely skip the 30-minute wait between notifications',
                value: prefs.minConfidence,
                min: 0.50,
                max: 0.95,
                divisions: 9,
                valueLabel: '${(prefs.minConfidence * 100).round()}%',
                color: GlassConstants.neonCyan,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(minConfidence: v),
              ),
              const Divider(height: 20),

              if (prefs.predictionMode != 'strict') ...[
                // Minimum chance (Smart mode floor)
                _SliderRow(
                  icon: Icons.filter_alt_rounded,
                  label: 'Minimum Chance',
                  subtitle: 'Apps less likely than this are ignored. 10% is the tested default; '
                      'higher saves RAM but misses apps you do open',
                  value: prefs.minChance,
                  min: 0.05,
                  max: 0.50,
                  divisions: 9,
                  valueLabel: '${(prefs.minChance * 100).round()}%',
                  color: GlassConstants.neonCyan,
                  onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(minChance: v),
                ),
                const Divider(height: 20),
              ],

              // Application Pre-loading Toggle
              _SettingRow(
                icon: Icons.rocket_launch_rounded,
                label: 'Application Pre-loading',
                subtitle: 'Load predicted apps into memory in the background so they open instantly (never apps already open)',
                accentColor: GlassConstants.neonGreen,
                value: prefs.appPreloadingEnabled,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(appPreloadingEnabled: v),
              ),
              const Divider(height: 20),

              // Pre-launch heavy apps (Android Studio, IntelliJ, ...)
              _SettingRow(
                icon: Icons.bolt_rounded,
                label: 'Pre-launch Heavy Apps',
                subtitle: 'Start Android Studio and other Java IDEs in the background (minimised) at the confidence bar '
                    '(85%+ at least), so they open in under a second. Uses RAM; quietly closed if you do not open it within 10 min.',
                accentColor: GlassConstants.neonGreen,
                value: prefs.prelaunchHeavyApps,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(prelaunchHeavyApps: v),
              ),
              const Divider(height: 20),

              // Max Preloaded Apps Stepper
              _ControlRow(
                icon: Icons.layers_rounded,
                label: 'Pre-loaded Applications',
                subtitle: 'How many predicted apps to keep ready (pinned apps count first)',
                color: GlassConstants.neonGreen,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                      onPressed: prefs.maxPreloadApps > 1
                          ? () => ref.read(appPrefsProvider.notifier).updateSetting(maxPreloadApps: prefs.maxPreloadApps - 1)
                          : null,
                    ),
                    Text(
                      '${prefs.maxPreloadApps}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                      onPressed: prefs.maxPreloadApps < 5
                          ? () => ref.read(appPrefsProvider.notifier).updateSetting(maxPreloadApps: prefs.maxPreloadApps + 1)
                          : null,
                    ),
                  ],
                ),
              ),
              const Divider(height: 20),

              // Inference Notifications
              _SettingRow(
                icon: Icons.notifications_active_rounded,
                label: 'Inference Notifications',
                subtitle: 'Windows toast when apps are pre-warmed, at most one every 30 minutes (apps above the '
                    'confidence bar notify at once). An app you closed waits 30 min before it is announced again. '
                    'Tap opens the app; with 2+ apps it offers "Open all".',
                value: prefs.predictionNotifications,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(predictionNotifications: v),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 4. Prediction Scheduling ───────────────────────
          _SectionWrapper(
            title: 'PREDICTION SCHEDULING',
            icon: Icons.schedule_rounded,
            iconColor: GlassConstants.neonCyan,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: GlassConstants.neonCyan.withValues(alpha: 0.12),
                      borderRadius: GlassConstants.smallRadius,
                    ),
                    child: const Icon(Icons.calendar_month_rounded, size: 20, color: GlassConstants.neonCyan),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Inference Blocking Windows', style: theme.textTheme.bodyLarge),
                        Text(
                          'Configure daily or weekly schedules to pause AI inference and pre-loading during gaming, meetings, or sleep.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => context.go(AppRoutes.scheduler),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                    label: const Text('MANAGE SCHEDULES'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GlassConstants.neonCyan,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 5. Green Mode (Power & Resource Saving) ────────
          _SectionWrapper(
            title: 'GREEN MODE (POWER & RESOURCE SAVING)',
            icon: Icons.eco_rounded,
            iconColor: GlassConstants.neonGreen,
            children: [
              _SettingRow(
                icon: isGreenOn ? Icons.eco_rounded : Icons.eco_outlined,
                label: 'Green Mode Master Status',
                subtitle: isGreenOn
                    ? 'Energy saving ACTIVE (${GreenIntervalNotifier.label(greenSecs)} context sampling)'
                    : 'Standard performance mode (3s context sampling)',
                accentColor: GlassConstants.neonGreen,
                value: isGreenOn,
                onChanged: (_) => ref.read(greenModeProvider.notifier).toggle(),
              ),
              const Divider(height: 20),
              _ControlRow(
                icon: Icons.timer_outlined,
                label: 'Green Mode Check Interval',
                subtitle: 'How often the engine checks your context while Green Mode is on',
                color: GlassConstants.neonGreen,
                trailing: DropdownButton<int>(
                  value: greenSecs,
                  underline: const SizedBox.shrink(),
                  dropdownColor: const Color(0xFF151515),
                  style: const TextStyle(fontSize: 12, color: GlassConstants.neonGreen, fontWeight: FontWeight.w700),
                  items: [
                    for (final s in GreenIntervalNotifier.choices)
                      DropdownMenuItem(value: s, child: Text(GreenIntervalNotifier.label(s))),
                  ],
                  onChanged: (v) {
                    if (v != null) ref.read(greenIntervalProvider.notifier).set(v);
                  },
                ),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.speed_rounded,
                label: 'Throttle Background Polling',
                subtitle: 'Reduce CPU & sensor polling frequency when Green Mode is active',
                accentColor: GlassConstants.neonGreen,
                value: prefs.greenReduceBg,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(greenReduceBg: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.battery_charging_full_rounded,
                label: 'Auto-Enable on Low Battery',
                subtitle: 'Automatically activate Green Mode when running on laptop battery below limit',
                accentColor: GlassConstants.neonGreen,
                value: prefs.greenAutoLowBattery,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(greenAutoLowBattery: v),
              ),
              const Divider(height: 20),
              _SliderRow(
                icon: Icons.battery_alert_rounded,
                label: 'Low Battery Activation Threshold',
                subtitle: 'Battery percentage that automatically triggers energy saving mode',
                value: prefs.greenBatteryThreshold.toDouble(),
                min: 10,
                max: 30,
                divisions: 4,
                valueLabel: '${prefs.greenBatteryThreshold}%',
                color: GlassConstants.neonGreen,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(greenBatteryThreshold: v.toInt()),
              ),
              const Divider(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: () => context.go(AppRoutes.greenMode),
                  icon: const Icon(Icons.open_in_new_rounded, size: 14, color: GlassConstants.neonGreen),
                  label: const Text('OPEN FULL GREEN MODE DASHBOARD', style: TextStyle(color: GlassConstants.neonGreen)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: GlassConstants.neonGreen),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 6. Context & Data Handling ─────────────────────
          _SectionWrapper(
            title: 'CONTEXT & DATA HANDLING',
            icon: Icons.dataset_rounded,
            iconColor: GlassConstants.neonAmber,
            children: [
              _SettingRow(
                icon: Icons.sensors_rounded,
                label: 'Context Awareness Engine',
                subtitle: 'Monitor system telemetry (Hour, RAM, Battery, Thermal, Network)',
                accentColor: GlassConstants.neonAmber,
                value: prefs.contextAwarenessEnabled,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(contextAwarenessEnabled: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.receipt_long_rounded,
                label: 'Behavioral Logging',
                subtitle: 'Record timestamped user application transitions into local database',
                accentColor: GlassConstants.neonAmber,
                value: prefs.contextLoggingEnabled,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(contextLoggingEnabled: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.window_rounded,
                label: 'Active Window & Process Tracking',
                subtitle: 'Extract active Win32 foreground process metadata for inference vector',
                accentColor: GlassConstants.neonAmber,
                value: prefs.appTrackingEnabled,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(appTrackingEnabled: v),
              ),
              const Divider(height: 20),
              _ControlRow(
                icon: Icons.auto_delete_rounded,
                label: 'Context Data Retention Policy',
                subtitle: 'Automatically purge historical snapshots older than the chosen period',
                color: GlassConstants.neonAmber,
                trailing: DropdownButton<int>(
                  value: prefs.dataRetentionDays,
                  dropdownColor: isDark ? const Color(0xFF171717) : Colors.white,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 7, child: Text('7 Days')),
                    DropdownMenuItem(value: 15, child: Text('15 Days')),
                    DropdownMenuItem(value: 30, child: Text('30 Days')),
                    DropdownMenuItem(value: 90, child: Text('90 Days')),
                    DropdownMenuItem(value: 0, child: Text('Keep Forever')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      ref.read(appPrefsProvider.notifier).updateSetting(dataRetentionDays: v);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 6b. Context Triggers & Gaming Mode (FR3.1, FR7.2) ──
          _SectionWrapper(
            title: 'CONTEXT TRIGGERS & GAMING MODE',
            icon: Icons.bolt_rounded,
            iconColor: GlassConstants.neonViolet,
            children: [
              _SettingRow(
                icon: Icons.restart_alt_rounded,
                label: 'Boot Trigger',
                subtitle: 'Capture context and predict right after Windows starts',
                accentColor: GlassConstants.neonViolet,
                value: prefs.triggerBoot,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(triggerBoot: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.lock_open_rounded,
                label: 'Screen Unlock Trigger',
                subtitle: 'Predict when you unlock the PC (session lock / unlock events)',
                accentColor: GlassConstants.neonViolet,
                value: prefs.triggerUnlock,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(triggerUnlock: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.headphones_rounded,
                label: 'Headphones / Audio Device Trigger',
                subtitle: 'React when the default audio output changes (headphones plugged or unplugged)',
                accentColor: GlassConstants.neonViolet,
                value: prefs.triggerAudio,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(triggerAudio: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.sports_esports_rounded,
                label: 'Gaming: Automatic Gaming Mode',
                subtitle: 'Turn on the game booster by itself when a game starts (Gamer profile turns this on)',
                accentColor: GlassConstants.neonViolet,
                value: prefs.gamingModeAuto,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(gamingModeAuto: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.notifications_paused_rounded,
                label: 'Gaming: Snooze ZARI Notifications',
                subtitle: 'No ZARI pop-ups while a game is running (other apps are not affected)',
                accentColor: GlassConstants.neonViolet,
                value: prefs.gamingSnooze,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(gamingSnooze: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.brightness_high_rounded,
                label: 'Gaming: Keep Screen On',
                subtitle: 'Stop the display from dimming or sleeping while a game is running',
                accentColor: GlassConstants.neonViolet,
                value: prefs.gamingKeepScreenOn,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(gamingKeepScreenOn: v),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 6c. Local Data, Model Merge & Encrypted Backup (FR8.1, FR8.2, FR4.2) ──
          _SectionWrapper(
            title: 'LOCAL DATA, MODEL & BACKUP',
            icon: Icons.storage_rounded,
            iconColor: GlassConstants.neonCyan,
            children: [
              _DataToolsCard(retentionDays: prefs.dataRetentionDays),
            ],
          ),
          const SizedBox(height: 20),

          // ── 7. Privacy & Data Governance ───────────────────
          _SectionWrapper(
            title: 'PRIVACY & DATA GOVERNANCE',
            icon: Icons.security_rounded,
            iconColor: GlassConstants.neonCyan,
            children: [
              _SettingRow(
                icon: Icons.shield_rounded,
                label: 'Local-Only Processing Mode',
                subtitle: 'Strictly isolate all model evaluations and data storage to this machine (zero telemetry uploads)',
                accentColor: GlassConstants.neonCyan,
                value: prefs.localProcessingOnly,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(localProcessingOnly: v),
              ),
              const Divider(height: 20),
              _SettingRow(
                icon: Icons.bug_report_rounded,
                label: 'Share Diagnostic & Performance Metrics',
                subtitle: 'Help improve ZARI by sending anonymous crash dumps and runtime latency stats',
                accentColor: GlassConstants.neonViolet,
                value: prefs.shareDiagnosticData,
                onChanged: (v) => ref.read(appPrefsProvider.notifier).updateSetting(shareDiagnosticData: v),
              ),
              const Divider(height: 20),

              // Data Management Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isExporting ? null : _exportData,
                      icon: _isExporting
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.file_download_outlined, size: 16),
                      label: const Text('EXPORT CONTEXT DATA (.JSON)'),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: GlassConstants.neonCyan),
                        foregroundColor: GlassConstants.neonCyan,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isClearing ? null : _confirmClearContext,
                      icon: const Icon(Icons.cleaning_services_rounded, size: 16, color: GlassConstants.neonAmber),
                      label: const Text('PURGE CONTEXT LOGS', style: TextStyle(color: GlassConstants.neonAmber)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: GlassConstants.neonAmber),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isClearing ? null : _confirmClearAllData,
                icon: const Icon(Icons.delete_forever_rounded, size: 16, color: GlassConstants.neonRed),
                label: const Text('DANGER ZONE: CLEAR ALL LOCAL USER DATA', style: TextStyle(color: GlassConstants.neonRed)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: GlassConstants.neonRed),
                  minimumSize: const Size(double.infinity, 44),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── 8. App Preferences & RAM Optimization ──────────
          _SectionWrapper(
            title: 'APP PREFERENCES & MEMORY OPTIMIZATION',
            icon: Icons.memory_rounded,
            iconColor: GlassConstants.neonGreen,
            children: [
              // Standby RAM clearing
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: GlassConstants.neonGreen.withValues(alpha: 0.12),
                      borderRadius: GlassConstants.smallRadius,
                    ),
                    child: const Icon(Icons.cleaning_services_rounded, size: 20, color: GlassConstants.neonGreen),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Instant Standby RAM Purge', style: theme.textTheme.bodyLarge),
                        Text(
                          'Release dormant memory cached by Windows standby lists using Win32 EmptyWorkingSet API.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final notifier = ref.read(systemMonitorProvider.notifier);
                      final ok = await notifier.clearStandbyRam();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(ok
                                ? '✅ Standby RAM purged successfully.'
                                : '❌ RAM clear failed — run ZARI as Administrator.'),
                            backgroundColor: ok ? GlassConstants.neonGreen : GlassConstants.neonRed,
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.flash_on_rounded, size: 14),
                    label: const Text('PURGE RAM'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GlassConstants.neonGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Pinned Applications List
              Row(
                children: [
                  const Icon(Icons.push_pin_rounded, size: 16, color: GlassConstants.neonCyan),
                  const SizedBox(width: 8),
                  const Text('Pinned Applications (Priority Preload)', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 18, color: GlassConstants.neonCyan),
                    onPressed: () => _showAddAppDialog(false),
                    tooltip: 'Add Pinned App',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final effectivePinned = prefs.pinnedApps
                      .where((app) => !AppNameMatcher.anyMatch(prefs.blacklistedApps, app))
                      .toList();
                  if (effectivePinned.isEmpty) {
                    return Text('No pinned apps configured.', style: theme.textTheme.bodyMedium);
                  }
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: effectivePinned.map((app) => Chip(
                      label: Text(app, style: const TextStyle(fontSize: 11)),
                      backgroundColor: GlassConstants.neonCyan.withValues(alpha: 0.12),
                      side: BorderSide(color: GlassConstants.neonCyan.withValues(alpha: 0.3)),
                      deleteIcon: const Icon(Icons.close_rounded, size: 14),
                      onDeleted: () => ref.read(appPrefsProvider.notifier).removePinned(app),
                    )).toList(),
                  );
                },
              ),
              const Divider(height: 24),

              // Blacklisted Applications List
              Row(
                children: [
                  const Icon(Icons.block_rounded, size: 16, color: GlassConstants.neonRed),
                  const SizedBox(width: 8),
                  const Text('Blacklisted Applications (Never Preload)', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 18, color: GlassConstants.neonRed),
                    onPressed: () => _showAddAppDialog(true),
                    tooltip: 'Add Blacklisted App',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final effectiveBlacklisted = prefs.blacklistedApps
                      .where((app) => !AppNameMatcher.anyMatch(prefs.pinnedApps, app))
                      .toList();
                  if (effectiveBlacklisted.isEmpty) {
                    return Text('No blacklisted apps configured.', style: theme.textTheme.bodyMedium);
                  }
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: effectiveBlacklisted.map((app) => Chip(
                      label: Text(app, style: const TextStyle(fontSize: 11)),
                      backgroundColor: GlassConstants.neonRed.withValues(alpha: 0.12),
                      side: BorderSide(color: GlassConstants.neonRed.withValues(alpha: 0.3)),
                      deleteIcon: const Icon(Icons.close_rounded, size: 14),
                      onDeleted: () => ref.read(appPrefsProvider.notifier).removeBlacklisted(app),
                    )).toList(),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 28),

          // Version Footer
          Center(
            child: Text(
              'Z.A.R.I. v1.0.0 (Thesis Release)  •  Win32 Desktop Engine  •  Flutter 3.35',
              style: const TextStyle(
                fontSize: 11,
                color: GlassConstants.neonCyan,
              ),
            ),
          ),
        ],
      ),
    );

    // Wide windows get an "On this page" index beside the long list of sections.
    return Entrance(
      id: 'settings',
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 1100) return body;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: body),
            SizedBox(width: 248, child: Padding(
              padding: EdgeInsets.fromLTRB(0, 10, g, 0),
              child: const _SectionIndex(),
            )),
          ],
        );
      }),
    );
  }
}

/// Section titles in page order; the index jumps to each one.
const _sectionTitles = [
  'AI MODEL TRAINING',
  'GENERAL SETTINGS',
  'ACCOUNT SETTINGS & PASSWORD MANAGEMENT',
  'PREDICTION ENGINE CONTROLS',
  'PREDICTION SCHEDULING',
  'GREEN MODE (POWER & RESOURCE SAVING)',
  'CONTEXT & DATA HANDLING',
  'CONTEXT TRIGGERS & GAMING MODE',
  'LOCAL DATA, MODEL & BACKUP',
  'PRIVACY & DATA GOVERNANCE',
  'APP PREFERENCES & MEMORY OPTIMIZATION',
];
final _sectionKeys = {for (final t in _sectionTitles) t: GlobalKey(debugLabel: t)};

class _SectionIndex extends StatelessWidget {
  const _SectionIndex();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('On this page', style: theme.textTheme.labelMedium),
        const SizedBox(height: 10),
        for (final t in _sectionTitles)
          InkWell(
            borderRadius: GlassConstants.smallRadius,
            onTap: () {
              final ctx = _sectionKeys[t]!.currentContext;
              if (ctx != null) {
                Scrollable.ensureVisible(ctx,
                    duration: Motion.of(context, Motion.slide), curve: Motion.travel, alignment: 0.02);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Text(sentenceCase(t),
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13)),
            ),
          ),
      ],
    );
  }
}

// ── Modular Section Wrapper ───────────────────────────────────
class _SectionWrapper extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Widget> children;

  const _SectionWrapper({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GlassCard(
      key: _sectionKeys[title],
      padding: const EdgeInsets.all(24),
      backgroundColor: isDark ? const Color(0xFF0D0D0D) : Colors.white,
      borderColor: isDark ? const Color(0xFF222222) : GlassConstants.borderWeak,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 10),
              Text(sentenceCase(title), style: theme.textTheme.titleMedium),
            ],
          ),
          const Divider(height: 20),
          ...children,
        ],
      ),
    );
  }
}

// ── Setting Row with Switch ───────────────────────────────────
class _SettingRow extends StatefulWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? accentColor;

  const _SettingRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.accentColor,
  });

  @override
  State<_SettingRow> createState() => _SettingRowState();
}

/// A switch row that confirms the change in place: a "Saved" check for 1.5 s.
class _SettingRowState extends State<_SettingRow> {
  int _saves = 0;   // a counter, so two quick changes keep the check up for the latest one

  void _changed(bool v) {
    widget.onChanged(v);
    final mine = ++_saves;
    setState(() {});
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted && mine == _saves) setState(() => _saves = 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final accent = widget.accentColor ?? GlassConstants.neonCyan;
    final icon = widget.icon, label = widget.label, subtitle = widget.subtitle, value = widget.value;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            borderRadius: GlassConstants.smallRadius,
          ),
          child: Icon(icon, size: 18, color: accent),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodyLarge),
              Text(subtitle, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.panel),
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: a, child: c)),
          child: _saves > 0
              ? Row(key: const ValueKey('saved'), mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.check_rounded, size: 14, color: GlassConstants.neonGreen),
                  const SizedBox(width: 4),
                  Text('Saved', style: theme.textTheme.labelSmall?.copyWith(color: GlassConstants.neonGreen)),
                  const SizedBox(width: 8),
                ])
              : const SizedBox.shrink(key: ValueKey('idle')),
        ),
        Switch(
          value: value,
          onChanged: _changed,
          activeThumbColor: accent,
          activeTrackColor: accent.withValues(alpha: 0.25),
        ),
      ],
    );
  }
}

// ── Control Row with Custom Trailing Widget ───────────────────
class _ControlRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final Widget trailing;

  const _ControlRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: GlassConstants.smallRadius,
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodyLarge),
              Text(subtitle, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        trailing,
      ],
    );
  }
}

// ── Slider Row ────────────────────────────────────────────────
class _SliderRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String valueLabel;
  final Color color;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.valueLabel,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: GlassConstants.smallRadius,
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.bodyLarge),
                  Text(subtitle, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: GlassConstants.pillRadius,
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Text(
                valueLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          activeColor: color,
          inactiveColor: color.withValues(alpha: 0.2),
          onChanged: onChanged,
        ),
      ],
    );
  }
}

// ── Model Intelligence Info Card ───────────────────────────────
class _ModelInfoCard extends StatelessWidget {
  final ModelInfo? modelInfo;
  final int slots;   // the user's apps-to-preload count
  const _ModelInfoCard({this.modelInfo, this.slots = 3});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trainedTime = modelInfo?.trainedAtLabel ?? 'Not trained yet';
    final acc = modelInfo?.preloadAccuracyLabel(slots) ?? '--';
    final rows = modelInfo?.datasetLabel ?? '--';

    return GlassCard(
      padding: const EdgeInsets.all(24),
      borderColor: GlassConstants.neonViolet.withValues(alpha: 0.35),
      backgroundColor: isDark ? const Color(0xFF151515) : Colors.white,
      shadows: GlassConstants.cardShadow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: GlassConstants.neonViolet.withValues(alpha: 0.12),
                  borderRadius: GlassConstants.smallRadius,
                ),
                child: const Icon(
                  Icons.psychology_rounded,
                  size: 22,
                  color: GlassConstants.neonViolet,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('AI model intelligence',
                          style: theme.textTheme.labelMedium?.copyWith(color: GlassConstants.neonViolet),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: GlassConstants.neonGreen.withValues(alpha: 0.12),
                            borderRadius: GlassConstants.pillRadius,
                            border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.3)),
                          ),
                          child: const Text(
                            'ONLINE • TFLITE',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: GlassConstants.neonGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Random Forest Classifier (time + device context, ${modelInfo?.numClasses ?? 7} target apps)',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 20),

          // ── Stat Grid ────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: _ModelStatTile(
                  label: 'LAST TRAINED',
                  value: trainedTime,
                  icon: Icons.history_rounded,
                  color: GlassConstants.neonCyan,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _ModelStatTile(
                  label: 'PRELOAD ACCURACY',
                  value: acc,
                  icon: Icons.verified_rounded,
                  color: GlassConstants.neonGreen,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _ModelStatTile(
                  label: 'DATASET SIZE',
                  value: rows,
                  icon: Icons.dataset_rounded,
                  color: GlassConstants.neonViolet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0D0D0D) : GlassConstants.inputBackground,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isDark ? const Color(0xFF222222) : GlassConstants.borderWeak),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Engine evaluates Hour, Day, Weekend, WiFi Signal, Bluetooth, Battery, Thermal & RAM metrics in real time.',
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted.withValues(alpha: 0.9),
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

class _ModelStatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _ModelStatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? const Color(0xFFF2F2F2) : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Account Security & Password Launcher Card ─────────────────
class _AccountSecurityLauncherCard extends ConsumerWidget {
  const _AccountSecurityLauncherCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final user = ref.watch(firebaseServiceProvider).currentUser;
    final email = user?.email ?? 'Offline / Local Session';
    final isEmailUser = user != null && user.email != null && user.email!.isNotEmpty;
    final isVerified = user?.emailVerified ?? false;

    return _SectionWrapper(
      title: 'ACCOUNT SETTINGS & PASSWORD MANAGEMENT',
      icon: Icons.shield_rounded,
      iconColor: GlassConstants.neonCyan,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: GlassConstants.neonCyan.withValues(alpha: 0.12),
                borderRadius: GlassConstants.smallRadius,
                border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.3)),
              ),
              child: const Icon(Icons.lock_reset_rounded, size: 22, color: GlassConstants.neonCyan),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        email,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: (isEmailUser
                                  ? (isVerified ? GlassConstants.neonGreen : GlassConstants.neonAmber)
                                  : GlassConstants.neonAmber)
                              .withValues(alpha: 0.12),
                          borderRadius: GlassConstants.pillRadius,
                          border: Border.all(
                            color: (isEmailUser
                                    ? (isVerified ? GlassConstants.neonGreen : GlassConstants.neonAmber)
                                    : GlassConstants.neonAmber)
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          isEmailUser ? (isVerified ? 'VERIFIED' : 'UNVERIFIED') : 'OFFLINE',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: isEmailUser
                                ? (isVerified ? GlassConstants.neonGreen : GlassConstants.neonAmber)
                                : GlassConstants.neonAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Change login password, manage verified email, send reset links, and configure session security.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            ElevatedButton.icon(
              onPressed: () => context.go(AppRoutes.accountSecurity),
              icon: const Icon(Icons.arrow_forward_rounded, size: 14),
              label: const Text('MANAGE ACCOUNT'),
              style: ElevatedButton.styleFrom(
                backgroundColor: GlassConstants.neonCyan,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
            ),
          ],
        ),
      ],
    );
  }
}


// ── Local data, model merge and encrypted backup (FR8.1, FR8.2, FR4.2) ──
class _DataToolsCard extends ConsumerStatefulWidget {
  final int retentionDays;
  const _DataToolsCard({required this.retentionDays});

  @override
  ConsumerState<_DataToolsCard> createState() => _DataToolsCardState();
}

class _DataToolsCardState extends ConsumerState<_DataToolsCard> {
  ({Map<String, int> rows, int sizeBytes, String path})? _stats;
  String? _status;
  bool _busy = false;
  DateTime? _lastBackup;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final s = await DatabaseHelper.instance.getStats();
    final uid = ref.read(firebaseServiceProvider).currentUser?.uid;
    final last = uid == null ? null : await ProfileBackupService.instance.lastBackupAt(uid);
    if (mounted) setState(() { _stats = s; _lastBackup = last; });
  }

  Future<void> _run(String label, Future<String> Function() job) async {
    setState(() { _busy = true; _status = '$label…'; });
    String msg;
    try {
      msg = await job();
    } catch (e) {
      msg = '$label failed: $e';
    }
    if (!mounted) return;
    setState(() { _busy = false; _status = msg; });
    await _refresh();
  }

  Future<String> _optimize() async {
    final keep = widget.retentionDays == 0 ? 3650 : widget.retentionDays;
    final before = _stats?.sizeBytes ?? 0;
    final removed = await DatabaseHelper.instance.optimize(keepDays: keep);
    final after = (await DatabaseHelper.instance.getStats()).sizeBytes;
    return 'Optimized: removed $removed rows older than $keep days, '
        '${_mb(before)} → ${_mb(after)} (newest 500 rows per table always kept).';
  }

  Future<String> _merge() async {
    final uid = ref.read(firebaseServiceProvider).currentUser?.uid;
    if (uid == null) return 'Sign in to merge with the cloud model.';
    final r = await ref.read(firebaseServiceProvider).syncModelWithConflictResolution(uid);
    final versions = [
      if (r.localVersion != null) 'local v${r.localVersion}',
      if (r.cloudVersion != null) 'cloud v${r.cloudVersion}',
    ].join(' vs ');
    return '${r.message}${versions.isEmpty ? '' : ' ($versions)'}';
  }

  Future<String> _backup() async {
    final uid = ref.read(firebaseServiceProvider).currentUser?.uid;
    if (uid == null) return 'Sign in to back up your profile.';
    final all = await DatabaseHelper.instance.getAllSettings()
      ..removeWhere((k, _) => k.startsWith('backup_key_') || k.startsWith('backup_salt_'));
    final ok = await ProfileBackupService.instance.backup(uid, {'settings': all, 'saved_at': DateTime.now().toIso8601String()});
    return ok
        ? 'Encrypted backup uploaded (${all.length} settings, AES-256-GCM, key from your password).'
        : 'No backup key on this PC yet – sign out and sign in again once to create it.';
  }

  Future<String> _restore() async {
    final uid = ref.read(firebaseServiceProvider).currentUser?.uid;
    if (uid == null) return 'Sign in to restore your profile.';
    final data = await ProfileBackupService.instance.restore(uid);
    if (data == null) return 'No encrypted backup found for this account.';
    final settings = (data['settings'] as Map?)?.cast<String, dynamic>() ?? const {};
    for (final e in settings.entries) {
      await DatabaseHelper.instance.setSetting(e.key, '${e.value}');
    }
    ref.invalidate(appPrefsProvider);
    return 'Restored ${settings.length} settings from the encrypted backup (${data['saved_at'] ?? 'unknown date'}).';
  }

  static String _mb(int bytes) => '${(bytes / 1048576).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = _stats;
    final mono = const TextStyle(fontSize: 11);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Local SQLite database', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        if (s == null)
          const LinearProgressIndicator()
        else ...[
          Text('Size ${_mb(s.sizeBytes)}  •  ${s.path}', style: mono),
          const SizedBox(height: 4),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [for (final e in s.rows.entries) Text('${e.key}: ${e.value}', style: mono)],
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run('Optimizing', _optimize),
              icon: const Icon(Icons.cleaning_services_rounded, size: 16),
              label: const Text('Optimize SQLite'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run('Merging models', _merge),
              icon: const Icon(Icons.merge_type_rounded, size: 16),
              label: const Text('Execute Merge Logic'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run('Encrypting backup', _backup),
              icon: const Icon(Icons.enhanced_encryption_rounded, size: 16),
              label: const Text('Encrypted Profile Backup'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run('Restoring backup', _restore),
              icon: const Icon(Icons.settings_backup_restore_rounded, size: 16),
              label: const Text('Restore Backup'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _lastBackup == null ? 'No encrypted backup in the cloud yet.' : 'Last encrypted backup: $_lastBackup',
          style: theme.textTheme.bodySmall,
        ),
        if (_status != null) ...[
          const SizedBox(height: 6),
          Text(_status!, style: theme.textTheme.bodySmall?.copyWith(color: GlassConstants.neonCyan)),
        ],
      ],
    );
  }
}
