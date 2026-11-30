// ============================================================
//  screens/shell/app_shell.dart
//  ZARI – shell v5
//  Floating sidebar with a live "Up next" card (the predicted
//  app's real icon), a top bar with Ctrl+K search and live status
//  chips, banners that push the page down, Ctrl+1..9 shortcuts.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../services/green_mode_service.dart';
import '../../services/cloud_sync_manager.dart';
import '../../services/theme_service.dart';
import '../../widgets/safety_overlay.dart';
import '../../core/motion/motion.dart';
import '../../services/engine_status_service.dart';
import '../../widgets/app_icon.dart';
import 'package:google_fonts/google_fonts.dart';

class _NavItem {
  final String   route;
  final IconData icon;
  final IconData activeIcon;
  final String   label;
  final String   section;
  const _NavItem({
    required this.route,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.section,
  });
}

// Grouped by what the user is doing; a header is drawn where the section changes.
const List<_NavItem> _navItems = [
  _NavItem(section: 'Monitor', route: AppRoutes.dashboard,  icon: Icons.space_dashboard_outlined, activeIcon: Icons.space_dashboard_rounded, label: 'Dashboard'),
  _NavItem(section: 'Monitor', route: AppRoutes.ramManager, icon: Icons.memory_outlined,       activeIcon: Icons.memory_rounded,       label: 'RAM manager'),
  _NavItem(section: 'Monitor', route: AppRoutes.zombie,     icon: Icons.bug_report_outlined,   activeIcon: Icons.bug_report_rounded,   label: 'Zombie processes'),
  _NavItem(section: 'Monitor', route: AppRoutes.safety,     icon: Icons.shield_outlined,       activeIcon: Icons.shield_rounded,       label: 'Safety'),
  _NavItem(section: 'Monitor', route: AppRoutes.logs,       icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'Logs'),
  _NavItem(section: 'Intelligence', route: AppRoutes.inference, icon: Icons.psychology_outlined, activeIcon: Icons.psychology_rounded, label: 'Inference'),
  _NavItem(section: 'Intelligence', route: AppRoutes.scheduler, icon: Icons.schedule_outlined,   activeIcon: Icons.schedule_rounded,   label: 'Schedule'),
  _NavItem(section: 'Intelligence', route: AppRoutes.greenMode, icon: Icons.eco_outlined,        activeIcon: Icons.eco_rounded,        label: 'Green mode'),
  _NavItem(section: 'Intelligence', route: AppRoutes.chatbot,   icon: Icons.smart_toy_outlined,  activeIcon: Icons.smart_toy_rounded,  label: 'Assistant'),
  _NavItem(section: 'Account', route: AppRoutes.profile,  icon: Icons.person_outlined,   activeIcon: Icons.person_rounded,   label: 'Profile'),
  _NavItem(section: 'Account', route: AppRoutes.settings, icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded, label: 'Settings'),
];

// Labelled sidebar on wide windows; icon rail when the 1024 px minimum leaves no room.
bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 1280;
double _railWidth(BuildContext context) => _wide(context) ? 248 : 72;

// Opaque status tint, so a banner over content never shows it through.
Color _tint(BuildContext context, Color c) =>
    Color.alphaBlend(c.withValues(alpha: 0.14), Theme.of(context).scaffoldBackgroundColor);

// ══════════════════════════════════════════════════════════════
class AppShell extends ConsumerWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor   = ref.watch(systemMonitorProvider);
    final syncState = ref.watch(cloudSyncProvider);
    final scheme    = Theme.of(context).colorScheme;
    final isDark    = Theme.of(context).brightness == Brightness.dark;

    final syncColor = switch (syncState.status) {
      SyncStatus.syncing => GlassConstants.neonCyan,
      SyncStatus.error   => GlassConstants.neonRed,
      _                  => GlassConstants.neonGreen,
    };

    return Scaffold(
      body: _NavShortcuts(
        child: Stack(
        children: [
          // One faint accent light from the top right, behind the page.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.9, -1.2),
                  radius: 1.1,
                  colors: [
                    scheme.primary.withValues(alpha: isDark ? 0.07 : 0.06),
                    scheme.primary.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                child: _ZariNavigationRail(),
              ),
              Expanded(child: Column(children: [
                const _TopBar(),
                // Banners sit above the page and push it down, never over its header.
                AnimatedSize(
                  duration: Motion.of(context, Motion.panel),
                  curve: Motion.ease,
                  alignment: Alignment.topCenter,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (monitor.isPredictionBlocked)
                      _Banner(
                        color: GlassConstants.neonViolet,
                        leading: const Icon(Icons.schedule_rounded, size: 14, color: GlassConstants.neonViolet),
                        text: 'Scheduler: prediction and preloading are paused for this time window.',
                      ),
                    if (syncState.status == SyncStatus.syncing || syncState.showSyncNotification)
                      _Banner(
                        color: syncColor,
                        leading: syncState.status == SyncStatus.syncing
                            ? SizedBox(
                                width: 12, height: 12,
                                child: CircularProgressIndicator(strokeWidth: 2, color: syncColor),
                              )
                            : Icon(
                                syncState.status == SyncStatus.error
                                    ? Icons.error_outline_rounded
                                    : Icons.check_circle_outline_rounded,
                                size: 14, color: syncColor,
                              ),
                        text: syncState.status == SyncStatus.syncing
                            ? 'Cloud sync: syncing ${syncState.totalUnsynced} pending local records…'
                            : (syncState.lastMessage ?? 'Cloud sync completed.'),
                        onClose: () => ref.read(cloudSyncProvider.notifier).dismissNotification(),
                      ),
                  ]),
                ),
                Expanded(child: child),
              ])),
            ],
          ),

          // Safety overlay
          // Not for RAM: it can sit at the limit for long, and the overlay would lock the app
          // (including the Safety screen where the limit is changed). The Safety screen shows it.
          if (monitor.safetyState.isBlocked && monitor.safetyState.reason != SafetyReason.ram)
            SafetyProtocolOverlay(message: monitor.safetyState.message),
        ],
      ),
      ),
    );
  }
}

/// Ctrl+1 … Ctrl+9 open the first nine pages and Ctrl+K opens search, wherever focus is.
class _NavShortcuts extends StatefulWidget {
  final Widget child;
  const _NavShortcuts({required this.child});
  @override
  State<_NavShortcuts> createState() => _NavShortcutsState();
}

class _NavShortcutsState extends State<_NavShortcuts> {
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !HardwareKeyboard.instance.isControlPressed) return false;
    if (e.physicalKey == PhysicalKeyboardKey.keyK && mounted) {
      showCommandPalette(context);
      return true;
    }
    final i = _digitKeys.indexOf(e.physicalKey); // physical: Ctrl changes the logical key on Windows
    if (i < 0 || i >= _navItems.length || !mounted) return false;
    context.go(_navItems[i].route);
    return true;
  }

  @override
  void initState() { super.initState(); HardwareKeyboard.instance.addHandler(_onKey); }
  @override
  void dispose() { HardwareKeyboard.instance.removeHandler(_onKey); super.dispose(); }
  @override
  Widget build(BuildContext context) => widget.child;
}

const _digitKeys = [
  PhysicalKeyboardKey.digit1, PhysicalKeyboardKey.digit2, PhysicalKeyboardKey.digit3,
  PhysicalKeyboardKey.digit4, PhysicalKeyboardKey.digit5, PhysicalKeyboardKey.digit6,
  PhysicalKeyboardKey.digit7, PhysicalKeyboardKey.digit8, PhysicalKeyboardKey.digit9,
];

class _Banner extends StatelessWidget {
  final Color color;
  final Widget leading;
  final String text;
  final VoidCallback? onClose;
  const _Banner({required this.color, required this.leading, required this.text, this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: _tint(context, color),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (onClose != null)
            IconButton(
              onPressed: onClose,
              tooltip: 'Dismiss',
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close_rounded, color: color),
            ),
        ],
      ),
    );
  }
}

// ── Sidebar ───────────────────────────────────────────────────
class _ZariNavigationRail extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location    = GoRouterState.of(context).matchedLocation;
    final isGreenMode = ref.watch(greenModeProvider);
    final isDarkMode  = ref.watch(themeModeProvider).value == ThemeMode.dark;
    final theme       = Theme.of(context);
    final scheme      = theme.colorScheme;
    final wide        = _wide(context);

    int selectedIndex = _navItems.indexWhere((item) => location.startsWith(item.route));
    if (selectedIndex == -1) selectedIndex = 0;

    final itemH   = _NavRailItem.extent(context, wide);
    final headerH = wide ? 34.0 : 14.0;

    // Top of each row, with a section header (or a gap on the rail) before each new section.
    final tops = <double>[];
    final rows = <Widget>[];
    var y = 0.0;
    for (var i = 0; i < _navItems.length; i++) {
      if (i == 0 || _navItems[i].section != _navItems[i - 1].section) {
        rows.add(SizedBox(
          height: headerH,
          child: wide
              ? Align(
                  alignment: const Alignment(-1, 0.6),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 26),
                    child: Text(_navItems[i].section.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(fontSize: 10)),
                  ),
                )
              : null,
        ));
        y += headerH;
      }
      tops.add(y);
      rows.add(_NavRailItem(
        item: _navItems[i],
        isActive: i == selectedIndex,
        wide: wide,
        shortcut: i < 9 ? 'Ctrl+${i + 1}' : null,
        onTap: () => context.go(_navItems[i].route),
      ));
      y += itemH;
    }

    final brand = isGreenMode ? GlassConstants.neonGreen : scheme.primary;

    return Container(
      width: _railWidth(context),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 22),

          // ── Brand lockup (mark turns green in Green Mode) ──
          Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 20 : 16),
            child: Row(
              mainAxisAlignment: wide ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Tooltip(
                  message: isGreenMode ? 'ZARI · Green Mode on' : 'ZARI',
                  child: AnimatedContainer(
                    duration: Motion.of(context, const Duration(milliseconds: 400)),
                    width: 36, height: 36,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [Color.lerp(brand, Colors.white, 0.18)!, brand],
                      ),
                      borderRadius: GlassConstants.smallRadius,
                      boxShadow: [
                        BoxShadow(color: brand.withValues(alpha: 0.35), blurRadius: 14, spreadRadius: -4, offset: const Offset(0, 6)),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text('Z', style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800, color: isGreenMode ? Colors.white : scheme.onPrimary, letterSpacing: -0.5,
                    )),
                  ),
                ),
                if (wide) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ZARI', style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700, letterSpacing: 0.4, height: 1.1)),
                        Text('Predictive preloading', style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),

          // ── Nav items: one highlight slides to the selected page ──
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: Motion.of(context, Motion.slide),
                    curve: Motion.travel,
                    top: tops[selectedIndex] + 1,
                    left: 12, right: 12, height: itemH - 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: theme.brightness == Brightness.dark ? 0.16 : 0.09),
                        borderRadius: GlassConstants.smallRadius,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 3, height: 16,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: GlassConstants.pillRadius,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
                ],
              ),
            ),
          ),

          // ── Up next: what ZARI expects you to open, with its real icon ──
          // Hidden on the dashboard, whose lead card already says it.
          if (wide && !location.startsWith(AppRoutes.dashboard))
            const Padding(padding: EdgeInsets.fromLTRB(12, 0, 12, 10), child: _UpNextCard()),

          // ── Footer: theme switch + version ──
          Divider(height: 1, indent: wide ? 20 : 16, endIndent: wide ? 20 : 16),
          Padding(
            padding: EdgeInsets.fromLTRB(wide ? 22 : 0, 8, wide ? 12 : 0, 12),
            child: wide
                ? Row(children: [
                    Text('v2.0', style: theme.textTheme.labelSmall),
                    const Spacer(),
                    _ThemeToggle(isDark: isDarkMode),
                  ])
                : Column(children: [
                    _ThemeToggle(isDark: isDarkMode),
                    const SizedBox(height: 2),
                    Text('v2.0', style: theme.textTheme.labelSmall),
                  ]),
          ),
        ],
      ),
    );
  }
}

class _ThemeToggle extends ConsumerWidget {
  final bool isDark;
  const _ThemeToggle({required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
        tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
        icon: AnimatedSwitcher(
          duration: Motion.of(context, Motion.panel),
          transitionBuilder: (c, a) => RotationTransition(
            turns: Tween(begin: 0.75, end: 1.0).animate(a),
            child: FadeTransition(opacity: a, child: c),
          ),
          child: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, key: ValueKey(isDark)),
        ),
      );
}

class _NavRailItem extends StatefulWidget {
  final _NavItem     item;
  final bool         isActive;
  final bool         wide;
  final String?      shortcut;
  final VoidCallback onTap;
  const _NavRailItem({required this.item, required this.isActive, required this.wide, this.shortcut, required this.onTap});

  /// Row height, grown with the user's text size.
  static double extent(BuildContext context, bool wide) => wide
      ? 22 + MediaQuery.textScalerOf(context).scale(13.5 * 1.3)
      : 48;
  @override
  State<_NavRailItem> createState() => _NavRailItemState();
}

class _NavRailItemState extends State<_NavRailItem> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = widget.isActive;

    final fg = active || _hovered ? scheme.onSurface : scheme.onSurfaceVariant;
    final icon = Icon(active ? widget.item.activeIcon : widget.item.icon,
        color: active ? scheme.primary : fg, size: 19);

    final row = AnimatedContainer(
      duration: Motion.of(context, _hovered ? Motion.hoverIn : Motion.hoverOut),
      height: _NavRailItem.extent(context, widget.wide) - 2,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      padding: EdgeInsets.only(left: widget.wide ? 14 : 0),
      // The active fill is the sliding highlight behind the items; hover gets a faint one.
      decoration: BoxDecoration(
        color: !active && _hovered ? scheme.onSurface.withValues(alpha: 0.05) : Colors.transparent,
        borderRadius: GlassConstants.smallRadius,
      ),
      child: widget.wide
          ? Row(children: [
              icon,
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.item.label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
            ])
          : Center(child: icon),
    );

    return Semantics(
      button: true,
      selected: active,
      label: widget.item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit:  (_) => setState(() { _hovered = false; _pressed = false; }),
        child: GestureDetector(
          onTapDown:   (_) => setState(() => _pressed = true),
          onTapCancel: ()  => setState(() => _pressed = false),
          onTapUp:     (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.97 : 1.0,
            duration: Motion.of(context, Motion.press),
            child: Tooltip(
              message: [if (!widget.wide) widget.item.label, ?widget.shortcut].join('  ·  '),
              waitDuration: const Duration(milliseconds: 500),
              child: row,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Up next (sidebar) ─────────────────────────────────────────
/// The engine's next-app prediction with the app's real icon; opens Inference.
class _UpNextCard extends ConsumerWidget {
  const _UpNextCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final st = ref.watch(engineStatusProvider).value;
    final app = st != null && st.isLive ? st.predictedApp : null;
    final p = st?.confidence ?? 0;
    final warm = app != null &&
        st!.preloads.any((x) => x.app == app && (x.state == 'warm' || x.state == 'warmed'));

    return Material(
      color: scheme.onSurface.withValues(alpha: 0.04),
      borderRadius: GlassConstants.defaultRadius,
      child: InkWell(
        borderRadius: GlassConstants.defaultRadius,
        onTap: () => context.go(AppRoutes.inference),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Up next', style: theme.textTheme.labelMedium),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: Motion.of(context, Motion.panel),
                child: Row(
                  key: ValueKey(app),
                  children: [
                    if (app != null) AppIcon(app, size: 34) else Icon(Icons.hourglass_empty_rounded, size: 26, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(app == null ? 'Learning' : _title(app),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall),
                          Text(app == null ? 'No confident guess yet' : warm ? 'Warm in RAM' : 'Predicted',
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: warm ? GlassConstants.neonGreen : null)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (app != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: GlassConstants.pillRadius,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: p),
                    duration: Motion.of(context, Motion.chart),
                    curve: Motion.ease,
                    builder: (_, v, __) => LinearProgressIndicator(
                      value: v, minHeight: 5,
                      backgroundColor: scheme.onSurface.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text('${(p * 100).toStringAsFixed(0)}% likely', style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "microsoft teams" -> "Microsoft Teams" (labels are stored lower case).
String _title(String app) => app
    .split(' ')
    .map((w) => w.isEmpty ? w : (w.length <= 2 ? w.toUpperCase() : w[0].toUpperCase() + w.substring(1)))
    .join(' ');

// ── Top bar ───────────────────────────────────────────────────
/// Search (Ctrl+K), live status chips and the profile button, above every page.
class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final st = ref.watch(engineStatusProvider).value;
    final ram = ref.watch(systemMonitorProvider).ramMetrics;
    final live = st != null && st.isLive;
    final ramPct = ram?.usagePercent;

    Widget chip(Widget lead, String text, {String? tip, Color? color}) => Tooltip(
          message: tip ?? '',
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: GlassConstants.pillRadius,
              border: Border.all(color: scheme.outline),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              lead,
              const SizedBox(width: 8),
              Text(text, style: theme.textTheme.labelLarge?.copyWith(
                  color: color ?? scheme.onSurface, letterSpacing: 0.2, fontWeight: FontWeight.w600)),
            ]),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 12, 10),
      child: Row(
        children: [
          // Search: looks like a field, opens the command palette.
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                color: scheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: GlassConstants.pillRadius,
                  side: BorderSide(color: scheme.outline),
                ),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => showCommandPalette(context),
                  child: SizedBox(
                    height: 40,
                    child: Row(children: [
                      const SizedBox(width: 14),
                      Icon(Icons.search_rounded, size: 18, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('Search pages and actions',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium),
                      ),
                      _Kbd('Ctrl K'),
                      const SizedBox(width: 8),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          if (MediaQuery.sizeOf(context).width >= 1100) ...[
            chip(
              Icon(Icons.memory_rounded, size: 16,
                  color: (ramPct ?? 0) > 85 ? GlassConstants.neonRed
                      : (ramPct ?? 0) > 65 ? GlassConstants.neonAmber : scheme.onSurfaceVariant),
              ramPct == null ? 'RAM --' : 'RAM ${ramPct.toStringAsFixed(0)}%',
              tip: ram == null ? null : '${ram.usedGb.toStringAsFixed(1)} of ${ram.totalGb.toStringAsFixed(0)} GB in use',
            ),
            const SizedBox(width: 8),
            if (st?.cpuTempC != null) ...[
              chip(Icon(Icons.thermostat_rounded, size: 16, color: scheme.onSurfaceVariant),
                  '${st!.cpuTempC!.toStringAsFixed(0)} °C',
                  tip: 'Preloading pauses at ${st.tempThresholdC.toStringAsFixed(0)} °C'),
              const SizedBox(width: 8),
            ],
          ],
          chip(
            Container(width: 8, height: 8, decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: !live ? GlassConstants.neonRed : st.safetyOk ? GlassConstants.neonGreen : GlassConstants.neonAmber,
            )),
            !live ? 'Engine stopped' : st.safetyOk ? 'Engine live' : 'Safety pause',
            tip: !live ? 'No engine update for over a minute' : 'Predicting every ${st.pollSeconds.toStringAsFixed(0)} s',
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Profile',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => context.go(AppRoutes.profile),
              child: CircleAvatar(
                radius: 19,
                backgroundColor: scheme.primary,
                child: Icon(Icons.person_rounded, size: 20, color: scheme.onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Kbd extends StatelessWidget {
  final String text;
  const _Kbd(this.text);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: scheme.outline),
      ),
      child: Text(text, style: GoogleFonts.dmMono(fontSize: 11, color: scheme.onSurfaceVariant)),
    );
  }
}

// ── Command palette (Ctrl+K) ──────────────────────────────────
class _Command {
  final String label, hint;
  final IconData icon;
  final void Function(BuildContext context, WidgetRef ref) run;
  const _Command(this.label, this.icon, this.run, [this.hint = '']);
}

List<_Command> _commands(WidgetRef ref) => [
      for (var i = 0; i < _navItems.length; i++)
        _Command('Go to ${_navItems[i].label.startsWith('RAM') ? _navItems[i].label : _navItems[i].label.toLowerCase()}', _navItems[i].icon,
            (c, _) => c.go(_navItems[i].route), i < 9 ? 'Ctrl ${i + 1}' : ''),
      _Command(ref.read(greenModeProvider) ? 'Turn green mode off' : 'Turn green mode on', Icons.eco_outlined,
          (_, r) => r.read(greenModeProvider.notifier).toggle()),
      _Command('Switch light / dark theme', Icons.contrast_rounded,
          (_, r) => r.read(themeModeProvider.notifier).toggle()),
      _Command('Account and security', Icons.shield_outlined, (c, _) => c.go(AppRoutes.accountSecurity)),
    ];

void showCommandPalette(BuildContext context) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (_) => const _CommandPalette(),
  );
}

class _CommandPalette extends ConsumerStatefulWidget {
  const _CommandPalette();
  @override
  ConsumerState<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends ConsumerState<_CommandPalette> {
  String _q = '';
  int _sel = 0;

  List<_Command> get _hits {
    final words = _q.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    return _commands(ref).where((c) => words.every(c.label.toLowerCase().contains)).toList();
  }

  void _run(_Command c) {
    final nav = Navigator.of(context);
    final shellContext = nav.context;
    nav.pop();
    c.run(shellContext, ref);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hits = _hits;
    if (_sel >= hits.length) _sel = hits.isEmpty ? 0 : hits.length - 1;

    return Align(
      alignment: const Alignment(0, -0.55),
      child: Material(
        color: scheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: GlassConstants.largeRadius, side: BorderSide(color: scheme.outline)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 560,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  setState(() => _sel = (_sel + 1).clamp(0, hits.isEmpty ? 0 : hits.length - 1)),
              const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                  setState(() => _sel = (_sel - 1).clamp(0, hits.isEmpty ? 0 : hits.length - 1)),
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() { _q = v; _sel = 0; }),
                  onSubmitted: (_) { if (hits.isNotEmpty) _run(hits[_sel]); },
                  style: theme.textTheme.titleMedium,
                  decoration: InputDecoration(
                    hintText: 'Search pages and actions',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 20),
                  ),
                ),
                const Divider(height: 1),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: hits.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('Nothing matches "$_q"', style: theme.textTheme.bodyMedium),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(8),
                          itemCount: hits.length,
                          itemBuilder: (_, i) => Material(
                            color: i == _sel ? scheme.primary.withValues(alpha: 0.12) : Colors.transparent,
                            borderRadius: GlassConstants.smallRadius,
                            child: ListTile(
                              dense: true,
                              shape: RoundedRectangleBorder(borderRadius: GlassConstants.smallRadius),
                              leading: Icon(hits[i].icon, size: 20, color: i == _sel ? scheme.primary : scheme.onSurfaceVariant),
                              title: Text(hits[i].label, style: theme.textTheme.titleSmall),
                              trailing: hits[i].hint.isEmpty ? null : _Kbd(hits[i].hint),
                              onTap: () => _run(hits[i]),
                              onFocusChange: (f) { if (f) setState(() => _sel = i); },
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
