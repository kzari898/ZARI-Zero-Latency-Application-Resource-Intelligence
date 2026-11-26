// ============================================================
//  widgets/app_icon.dart
//  An app's real Windows icon (AppIconService); a neutral
//  monogram tile while it loads or when the exe is unknown.
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';

import '../services/app_icon_service.dart';

class AppIcon extends StatelessWidget {
  /// App label ("spotify") or process name ("msedge.exe").
  final String app;
  final double size;
  const AppIcon(this.app, {super.key, this.size = 28});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: FutureBuilder<File?>(
        future: AppIconService.instance.iconFor(app),
        builder: (context, snap) {
          final f = snap.data;
          if (f == null) return _Monogram(app, size);
          return Image.file(
            f,
            width: size,
            height: size,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            semanticLabel: app,
            errorBuilder: (_, __, ___) => _Monogram(app, size),
          );
        },
      ),
    );
  }
}

class _Monogram extends StatelessWidget {
  final String app;
  final double size;
  const _Monogram(this.app, this.size);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final letter = app.trim().isEmpty ? '?' : app.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Text(letter,
          style: TextStyle(fontSize: size * 0.46, fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant)),
    );
  }
}

/// Quiet mark for an empty or idle state: one icon in a soft tile.
class EmptyMark extends StatelessWidget {
  final IconData icon;
  final Color? color;
  const EmptyMark(this.icon, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
      child: Icon(icon, color: c, size: 26),
    );
  }
}
