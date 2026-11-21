// ============================================================
//  widgets/avatar_picker_dialog.dart
//  Interactive Glass Avatar & Camera Selection Modal
//  Supports File Upload, Windows Camera trigger, and Cyber Presets.
// ============================================================

import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';
import 'glass_card.dart';

class AvatarPickerDialog extends StatefulWidget {
  final String? currentPhotoPath;
  final ValueChanged<String?> onPhotoSelected;

  const AvatarPickerDialog({
    super.key,
    required this.currentPhotoPath,
    required this.onPhotoSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required String? currentPhotoPath,
    required ValueChanged<String?> onPhotoSelected,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AvatarPickerDialog(
        currentPhotoPath: currentPhotoPath,
        onPhotoSelected: onPhotoSelected,
      ),
    );
  }

  @override
  State<AvatarPickerDialog> createState() => _AvatarPickerDialogState();
}

class _AvatarPickerDialogState extends State<AvatarPickerDialog> {
  bool _isLaunchingCamera = false;

  Future<void> _pickFromDisk() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!;
        widget.onPhotoSelected(path);
        if (mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open file picker: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    }
  }

  Future<void> _openWindowsCamera() async {
    setState(() => _isLaunchingCamera = true);
    try {
      if (Platform.isWindows) {
        // Launch Windows 10/11 Camera app via URI handler
        await Process.run('cmd', ['/c', 'start', 'microsoft.windows.camera:'], runInShell: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('📸 Windows Camera launched! Take your photo, then click "Select from Camera Roll".'),
              duration: Duration(seconds: 5),
              backgroundColor: GlassConstants.neonCyan,
            ),
          );
        }
      } else {
        // Fallback to disk picker on other platforms
        await _pickFromDisk();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not launch Windows camera: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLaunchingCamera = false);
    }
  }

  Future<void> _pickFromCameraRoll() async {
    try {
      // Default Camera Roll directory on Windows
      String? initialDir;
      if (Platform.isWindows) {
        final userProfile = Platform.environment['USERPROFILE'];
        if (userProfile != null) {
          final cameraRoll = '$userProfile\\Pictures\\Camera Roll';
          if (Directory(cameraRoll).existsSync()) {
            initialDir = cameraRoll;
          } else {
            initialDir = '$userProfile\\Pictures';
          }
        }
      }

      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        initialDirectory: initialDir,
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!;
        widget.onPhotoSelected(path);
        if (mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error opening Camera Roll: $e'),
            backgroundColor: GlassConstants.neonRed,
          ),
        );
      }
    }
  }

  void _removePhoto() {
    widget.onPhotoSelected(null);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: GlassCard(
          padding: const EdgeInsets.all(28),
          borderColor: GlassConstants.neonViolet.withValues(alpha: 0.35),
          backgroundColor: isDark ? const Color(0xFF12151A) : Colors.white,
          shadows: GlassConstants.cardShadow,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: GlassConstants.neonViolet.withValues(alpha: 0.12),
                      borderRadius: GlassConstants.smallRadius,
                    ),
                    child: const Icon(Icons.add_a_photo_rounded, size: 20, color: GlassConstants.neonViolet),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CHANGE PROFILE PHOTO',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Upload an image or snap a photo with your webcam',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(height: 1),
              const SizedBox(height: 24),

              // Action Options Grid
              Row(
                children: [
                  Expanded(
                    child: _OptionTile(
                      icon: Icons.folder_open_rounded,
                      title: 'Upload Image',
                      subtitle: 'Choose from disk (PNG, JPG)',
                      color: GlassConstants.neonCyan,
                      onTap: _pickFromDisk,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _OptionTile(
                      icon: Icons.camera_alt_rounded,
                      title: 'Open Camera',
                      subtitle: 'Snap with Windows Camera',
                      color: GlassConstants.neonViolet,
                      isLoading: _isLaunchingCamera,
                      onTap: _openWindowsCamera,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Camera Roll Quick Picker
              InkWell(
                onTap: _pickFromCameraRoll,
                borderRadius: GlassConstants.defaultRadius,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: (isDark ? const Color(0xFF1C2128) : GlassConstants.violetFill).withValues(alpha: 0.5),
                    borderRadius: GlassConstants.defaultRadius,
                    border: Border.all(
                      color: (isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.photo_library_rounded, size: 18, color: GlassConstants.neonViolet),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Select from Camera Roll folder',
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFFE6E8EB) : GlassConstants.textPrimary,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: GlassConstants.neonViolet),
                    ],
                  ),
                ),
              ),

              if (widget.currentPhotoPath != null && widget.currentPhotoPath!.isNotEmpty) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _removePhoto,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: GlassConstants.neonRed),
                  label: const Text('Remove Current Photo', style: TextStyle(color: GlassConstants.neonRed)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: GlassConstants.neonRed.withValues(alpha: 0.5)),
                    minimumSize: const Size(double.infinity, 44),
                  ),
                ),
              ],

              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  final bool isLoading;

  const _OptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: GlassConstants.defaultRadius,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.08 : 0.05),
            borderRadius: GlassConstants.defaultRadius,
            border: Border.all(color: color.withValues(alpha: 0.25), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: isLoading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: color),
                      )
                    : Icon(icon, size: 20, color: color),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark ? const Color(0xFFE6E8EB) : GlassConstants.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
