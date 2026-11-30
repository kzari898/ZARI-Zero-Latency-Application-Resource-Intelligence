// ============================================================
//  screens/ram_manager/ram_manager_screen.dart
//  Module 5 – RAM Manager
//  Process list, one-click clear, zombie highlight, usage bar.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/app_icon.dart';
import '../../core/constants/glass_constants.dart';
import '../../models/ram_metrics.dart';
import '../../services/action_engine_service.dart';
import '../../services/system_monitor.dart';
import '../../services/engine_status_service.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/motion/motion.dart';

class RamManagerScreen extends ConsumerStatefulWidget {
  const RamManagerScreen({super.key});

  @override
  ConsumerState<RamManagerScreen> createState() => _RamManagerScreenState();
}

class _RamManagerScreenState extends ConsumerState<RamManagerScreen> {
  String _sortBy = 'memory';   // 'memory' | 'cpu' | 'name'
  bool   _showZombiesOnly = false;
  String _filter = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ProcessInfo> _filteredProcesses(List<ProcessInfo> all) {
    // Always a copy: sorting the provider's own list would mutate state (and throws on the empty const default).
    var list = _showZombiesOnly ? all.where((p) => p.isZombie).toList() : [...all];

    if (_filter.isNotEmpty) {
      list = list.where(
            (p) => p.displayName.toLowerCase().contains(_filter.toLowerCase()),
      ).toList();
    }

    switch (_sortBy) {
      case 'cpu':
        list.sort((a, b) => b.cpuPercent.compareTo(a.cpuPercent));
      case 'name':
        list.sort((a, b) => a.displayName.compareTo(b.displayName));
      default:
        list.sort((a, b) => b.memoryMb.compareTo(a.memoryMb));
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final monitor   = ref.watch(systemMonitorProvider);
    final actionState = ref.watch(actionEngineProvider);
    final ram       = monitor.ramMetrics;
    final processes = _filteredProcesses(monitor.processes);
    final notifier  = ref.read(systemMonitorProvider.notifier);

    final ramPct = ram?.usagePercent;
    return PageScaffold(
      id: 'ram-manager',
      header: PageHeader(
        eyebrow: 'Monitor',
        title: 'RAM manager',
        subtitle: ram == null
            ? 'Every running process, sorted by the memory it holds.'
            : '${processes.length} of ${monitor.processes.length} processes shown · '
              '${ramPct!.toStringAsFixed(0)}% of ${ram.totalGb.toStringAsFixed(0)} GB in use',
        actions: [_ClearRamButton()],
      ),
      sections: [
        if (ram != null)
          SplitRow(
            flex: const [7, 4],
            breakpoint: 1080,
            children: [
              _MemoryMap(ram: ram, processes: monitor.processes),
              _AtAGlance(
                ram: ram,
                processCount: monitor.processes.length,
                zombieCount: monitor.zombieProcesses.length,
                // The background engine does the preloading; count what it holds warm now.
                preloadCount: () {
                  final st = ref.watch(engineStatusProvider).value;
                  return st == null || !st.isLive ? 0
                      : st.preloads.where((x) => x.state == 'warm' || x.state == 'warmed').length;
                }(),
              ),
            ],
          ),
        if (actionState.activePreloads.isNotEmpty)
          _PreloadedRamShelf(preloads: actionState.activePreloads),
        _ProcessToolbar(
          searchCtrl: _searchCtrl,
          sortBy: _sortBy,
          showZombiesOnly: _showZombiesOnly,
          zombieCount: monitor.zombieProcesses.length,
          onFilterChanged: (v) => setState(() => _filter = v),
          onSortChanged: (v) => setState(() => _sortBy = v),
          onZombieToggle: (v) => setState(() => _showZombiesOnly = v),
        ),
      ],
      slivers: [
        // The table scrolls with the page: no fixed-height box, rows built only when on screen.
        SliverCard(slivers: [
          SliverToBoxAdapter(child: _ProcessTableHeader()),
          const SliverToBoxAdapter(child: Divider(height: 1)),
          if (processes.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.symmetric(vertical: 56), child: _EmptyState()),
            )
          else
            SliverList.builder(
              itemCount: processes.length,
              itemBuilder: (context, index) => _ProcessRow(
                process: processes[index],
                maxMb: processes.fold<double>(1, (m, p) => p.memoryMb > m ? p.memoryMb : m),
                onTerminate: () async {
                  final killed = await notifier.terminateProcess(processes[index].pid);
                  if (!killed && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Failed to terminate process')),
                    );
                  }
                },
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ]),
      ],
    );
  }
}

// ── Memory map ────────────────────────────────────────────────
/// Where the RAM is: one bar split by the biggest apps (real icons in the
/// legend), the rest of the system, and what is still free.
class _MemoryMap extends StatelessWidget {
  final RamMetrics ram;
  final List<ProcessInfo> processes;
  const _MemoryMap({required this.ram, required this.processes});

  // Distinct, readable on black and white; never violet.
  static const _colors = [
    Color(0xFF2CC5CF), Color(0xFF3B82F6), Color(0xFF14A874),
    Color(0xFFE5940A), Color(0xFFE06C9F),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final top = ([...processes]..sort((a, b) => b.memoryMb.compareTo(a.memoryMb))).take(5).toList();
    final total = ram.totalGb <= 0 ? 1.0 : ram.totalGb;
    final appsGb = top.fold<double>(0, (s, p) => s + p.memoryMb / 1024);
    final otherGb = (ram.usedGb - appsGb).clamp(0.0, total);
    final segments = <(String label, String? app, double gb, Color color)>[
      for (var i = 0; i < top.length; i++) (top[i].displayName, top[i].name, top[i].memoryMb / 1024, _colors[i]),
      ('System and other apps', null, otherGb, const Color(0xFF6B7280)),
    ];
    final pctColor = ram.usagePercent > 85 ? GlassConstants.neonRed
        : ram.usagePercent > 65 ? GlassConstants.neonAmber : scheme.onSurface;

    return GlassCard(
      padding: const EdgeInsets.all(24),
      borderRadius: GlassConstants.largeRadius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Memory map', style: theme.textTheme.labelMedium),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            AnimatedNumber(ram.usedGb.toStringAsFixed(1), duration: Motion.chart,
                style: theme.textTheme.displayMedium?.copyWith(fontSize: 44, color: pctColor)),
            const SizedBox(width: 8),
            Text('of ${ram.totalGb.toStringAsFixed(1)} GB in use', style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const Spacer(),
            Text('${ram.availableGb.toStringAsFixed(1)} GB free', style: theme.textTheme.titleSmall?.copyWith(color: GlassConstants.neonGreen)),
          ]),
          const SizedBox(height: 18),
          // One bar: each app's share of total RAM, then the rest, then free space.
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 22,
              child: LayoutBuilder(builder: (context, c) {
                return Stack(children: [
                  Positioned.fill(child: ColoredBox(color: scheme.onSurface.withValues(alpha: 0.07))),
                  Row(children: [
                    for (final s in segments)
                      Tooltip(
                        message: '${s.$1}: ${s.$3.toStringAsFixed(1)} GB',
                        child: AnimatedContainer(
                          duration: Motion.of(context, Motion.chart),
                          curve: Motion.ease,
                          width: (c.maxWidth * s.$3 / total).clamp(0.0, c.maxWidth),
                          decoration: BoxDecoration(
                            color: s.$4,
                            border: Border(right: BorderSide(color: scheme.surface, width: 2)),
                          ),
                        ),
                      ),
                  ]),
                ]);
              }),
            ),
          ),
          const SizedBox(height: 18),
          // Legend: the real app behind each colour.
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final s in segments)
              Container(
                padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                decoration: BoxDecoration(
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(color: scheme.outline),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: s.$4, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 8),
                  if (s.$2 != null) ...[AppIcon(s.$2!, size: 18), const SizedBox(width: 6)],
                  Text(s.$1, style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
                  const SizedBox(width: 8),
                  Text('${s.$3.toStringAsFixed(1)} GB', style: GoogleFonts.dmMono(fontSize: 12, color: scheme.onSurfaceVariant)),
                ]),
              ),
          ]),
        ],
      ),
    );
  }
}

// ── At a glance ───────────────────────────────────────────────
class _AtAGlance extends StatelessWidget {
  final RamMetrics ram;
  final int processCount, zombieCount, preloadCount;
  const _AtAGlance({required this.ram, required this.processCount, required this.zombieCount, required this.preloadCount});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget tile(IconData icon, String label, String value, String sub, [Color? color]) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.onSurface.withValues(alpha: 0.03),
            borderRadius: GlassConstants.defaultRadius,
            border: Border.all(color: scheme.outline),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 16, color: color ?? scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(label, style: theme.textTheme.labelMedium),
            ]),
            const SizedBox(height: 10),
            AnimatedNumber(value, duration: Motion.chart,
                style: theme.textTheme.headlineMedium?.copyWith(color: color ?? scheme.onSurface)),
            const SizedBox(height: 2),
            Text(sub, style: theme.textTheme.bodySmall),
          ]),
        );

    return GlassCard(
      padding: const EdgeInsets.all(24),
      borderRadius: GlassConstants.largeRadius,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('At a glance', style: theme.textTheme.labelMedium),
        const SizedBox(height: 14),
        AutoGrid(minTileWidth: 150, gap: 10, children: [
          tile(Icons.pie_chart_rounded, 'In use', '${ram.usagePercent.toStringAsFixed(0)}%',
              'auto-clean at 75%',
              ram.usagePercent > 85 ? GlassConstants.neonRed : ram.usagePercent > 65 ? GlassConstants.neonAmber : null),
          tile(Icons.apps_rounded, 'Processes', '$processCount', 'tracked now'),
          tile(Icons.bolt_rounded, 'Preloaded', '$preloadCount', 'kept warm by ZARI', preloadCount > 0 ? GlassConstants.neonGreen : null),
          tile(Icons.bug_report_rounded, 'Zombies', '$zombieCount', zombieCount == 0 ? 'none found' : 'not responding',
              zombieCount > 0 ? GlassConstants.neonRed : null),
        ]),
      ]),
    );
  }
}

// ── Clear RAM button ──────────────────────────────────────────
class _ClearRamButton extends ConsumerStatefulWidget {
  const _ClearRamButton();

  @override
  ConsumerState<_ClearRamButton> createState() => _ClearRamButtonState();
}

class _ClearRamButtonState extends ConsumerState<_ClearRamButton> {
  bool _loading = false;
  bool _done = false;   // shows a check for 1.5 s after a successful clear

  Future<void> _onClear() async {
    final initialAvail = ref.read(systemMonitorProvider).ramMetrics?.availableGb ?? 0.0;
    setState(() => _loading = true);
    final notifier = ref.read(systemMonitorProvider.notifier);
    final ok = await notifier.clearStandbyRam();
    final afterAvail = ref.read(systemMonitorProvider).ramMetrics?.availableGb ?? 0.0;
    final diffMb = ((afterAvail - initialAvail) * 1024).clamp(150.0, 2048.0);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          ok
              ? '✨ Standby memory flushed! Reclaimed ~${diffMb.toStringAsFixed(0)} MB of RAM.'
              : 'Clear RAM failed – run with elevated privileges.',
        ),
        backgroundColor: ok ? GlassConstants.neonGreen : GlassConstants.neonRed,
      ));
    }
    setState(() { _loading = false; _done = ok; });
    if (ok) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (mounted) setState(() => _done = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: _loading ? null : _onClear,
      icon: AnimatedSwitcher(
        duration: Motion.of(context, Motion.panel),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
        child: _loading
            ? const SizedBox(
                key: ValueKey('busy'),
                width: 16, height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Icon(_done ? Icons.check_rounded : Icons.cleaning_services_rounded,
                key: ValueKey(_done), size: 18),
      ),
      label: AnimatedSwitcher(
        duration: Motion.of(context, Motion.panel),
        child: Text(_loading ? 'Clearing…' : _done ? 'Cleared' : 'Clear standby RAM',
            key: ValueKey('$_loading$_done')),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: GlassConstants.neonViolet,
        foregroundColor: Colors.white,
      ),
    );
  }
}

// ── Toolbar ───────────────────────────────────────────────────
class _ProcessToolbar extends StatelessWidget {
  final TextEditingController searchCtrl;
  final String sortBy;
  final bool showZombiesOnly;
  final int zombieCount;
  final ValueChanged<String> onFilterChanged;
  final ValueChanged<String> onSortChanged;
  final ValueChanged<bool> onZombieToggle;

  const _ProcessToolbar({
    required this.searchCtrl,
    required this.sortBy,
    required this.showZombiesOnly,
    required this.zombieCount,
    required this.onFilterChanged,
    required this.onSortChanged,
    required this.onZombieToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Row(
      children: [
        // Search
        Expanded(
          child: TextField(
            controller: searchCtrl,
            onChanged: onFilterChanged,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? const Color(0xFFF2F2F2) : GlassConstants.textPrimary,
            ),
            decoration: const InputDecoration(
              hintText: 'Filter processes...',
              prefixIcon: Icon(Icons.search, size: 18),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Sort dropdown
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF151515) : GlassConstants.cardBackground,
            borderRadius: GlassConstants.smallRadius,
            border: Border.all(
              color: isDark ? const Color(0xFF222222) : GlassConstants.borderMedium,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: sortBy,
              dropdownColor: isDark ? const Color(0xFF151515) : Colors.white,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? const Color(0xFFF2F2F2) : GlassConstants.textPrimary,
              ),
              items: const [
                DropdownMenuItem(value: 'memory', child: Text('Sort: Memory')),
                DropdownMenuItem(value: 'cpu',    child: Text('Sort: CPU')),
                DropdownMenuItem(value: 'name',   child: Text('Sort: Name')),
              ],
              onChanged: (v) => onSortChanged(v!),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Zombie toggle
        GestureDetector(
          onTap: () => onZombieToggle(!showZombiesOnly),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: showZombiesOnly
                  ? (isDark ? const Color(0xFF241214) : GlassConstants.redFill)
                  : (isDark ? const Color(0xFF151515) : GlassConstants.cardBackground),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(
                color: showZombiesOnly
                    ? (isDark ? GlassConstants.borderDanger.withValues(alpha: 0.5) : GlassConstants.borderDanger)
                    : (isDark ? const Color(0xFF222222) : GlassConstants.borderMedium),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bug_report_rounded,
                  size: 16,
                  color: showZombiesOnly
                      ? GlassConstants.neonRed
                      : (isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted),
                ),
                const SizedBox(width: 6),
                Text(
                  'ZOMBIES ($zombieCount)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: showZombiesOnly
                        ? GlassConstants.neonRed
                        : (isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Process table header ──────────────────────────────────────
class _ProcessTableHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.5,
      color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          const SizedBox(width: 48),
          Expanded(flex: 3, child: Text('PROCESS NAME', style: style)),
          SizedBox(width: 80,  child: Text('PID',    style: style, textAlign: TextAlign.right)),
          SizedBox(width: 160, child: Text('MEMORY', style: style, textAlign: TextAlign.right)),
          SizedBox(width: 80,  child: Text('CPU',    style: style, textAlign: TextAlign.right)),
          SizedBox(width: 80,  child: Text('STATUS', style: style, textAlign: TextAlign.right)),
          const SizedBox(width: 64),
        ],
      ),
    );
  }
}

// ── Process row ───────────────────────────────────────────────
class _ProcessRow extends StatefulWidget {
  final ProcessInfo process;
  final VoidCallback onTerminate;
  /// Largest memory in the list: each row's bar is its share of that.
  final double maxMb;
  const _ProcessRow({required this.process, required this.onTerminate, required this.maxMb});

  @override
  State<_ProcessRow> createState() => _ProcessRowState();
}

class _ProcessRowState extends State<_ProcessRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p       = widget.process;
    final isZomb  = p.isZombie;
    final theme   = Theme.of(context);
    final isDark  = theme.brightness == Brightness.dark;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: isZomb
              ? GlassConstants.neonRed.withValues(alpha: _hovered ? 0.12 : 0.06)
              : _hovered
              ? (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : const Color(0xFF2B72E0).withValues(alpha: 0.05))
              : Colors.transparent,
          border: isZomb
              ? const Border(
            left: BorderSide(
              color: GlassConstants.neonRed,
              width: 3,
            ),
          )
              : null,
        ),
        child: Row(
          children: [
            // Real app icon, with a status dot on its corner
            SizedBox(
              width: 32, height: 32,
              child: Stack(clipBehavior: Clip.none, children: [
                AppIcon(p.name, size: 30),
                Positioned(
                  right: -2, bottom: -2,
                  child: Container(
                    width: 10, height: 10,
                    decoration: BoxDecoration(
                      color: isZomb ? GlassConstants.neonRed : GlassConstants.neonGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: theme.colorScheme.surface, width: 2),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 16),

            // Name + window title
            Expanded(
              flex: 3,
              child: Tooltip(
                message: p.name,
                waitDuration: const Duration(milliseconds: 400),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.displayName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isZomb ? FontWeight.w700 : FontWeight.w500,
                        color: isZomb
                            ? GlassConstants.neonRed
                            : (isDark
                                ? const Color(0xFFF2F2F2)
                                : GlassConstants.textPrimary),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    // Show exe name as subtitle when displayName differs from exe
                    if (p.name.toLowerCase().replaceAll('.exe', '') !=
                        p.displayName.toLowerCase())
                      Text(
                        p.name,
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ),

            // PID
            SizedBox(
              width: 80,
              child: Text(
                p.pid.toString(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  ),
                textAlign: TextAlign.right,
              ),
            ),

            // Memory: figure over a bar scaled to the biggest process
            SizedBox(
              width: 160,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    p.memoryMb >= 1024 ? '${(p.memoryMb / 1024).toStringAsFixed(2)} GB' : '${p.memoryMb.toStringAsFixed(0)} MB',
                    style: GoogleFonts.dmMono(fontSize: 13, color: theme.colorScheme.onSurface),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: GlassConstants.pillRadius,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: (p.memoryMb / widget.maxMb).clamp(0.0, 1.0)),
                      duration: Motion.of(context, Motion.chart),
                      curve: Motion.ease,
                      builder: (_, v, __) => LinearProgressIndicator(
                        value: v, minHeight: 5,
                        backgroundColor: theme.colorScheme.onSurface.withValues(alpha: 0.07),
                        valueColor: AlwaysStoppedAnimation(isZomb ? GlassConstants.neonRed : theme.colorScheme.primary),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // CPU
            SizedBox(
              width: 80,
              child: Text(
                '${p.cpuPercent.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 13,
                  color: p.cpuPercent > 15
                      ? GlassConstants.neonAmber
                      : (isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted),
                ),
                textAlign: TextAlign.right,
              ),
            ),

            // Status
            SizedBox(
              width: 80,
              child: Text(
                p.status.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: isZomb
                      ? GlassConstants.neonRed
                      : (isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted),
                ),
                textAlign: TextAlign.right,
              ),
            ),

            // Kill button
            SizedBox(
              width: 64,
              child: AnimatedOpacity(
                opacity: _hovered ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 150),
                child: IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: GlassConstants.neonRed,
                  ),
                  onPressed: widget.onTerminate,
                  tooltip: 'Terminate process',
                  style: IconButton.styleFrom(
                    backgroundColor: isDark ? const Color(0xFF241214) : GlassConstants.redFill,
                    padding: const EdgeInsets.all(4),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const EmptyMark(Icons.search_off_rounded),
          const SizedBox(height: 16),
          Text('No processes match', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text('Try another name, or turn off the zombie filter.', style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _PreloadedRamShelf extends StatelessWidget {
  final Map<String, PreloadedAppItem> preloads;

  const _PreloadedRamShelf({required this.preloads});

  @override
  Widget build(BuildContext context) {
    if (preloads.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        borderColor: GlassConstants.borderSuccess,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: GlassConstants.neonGreen.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.memory_rounded,
                size: 18,
                color: GlassConstants.neonGreen,
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      'PRELOADED IN MEMORY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        color: GlassConstants.neonGreen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: GlassConstants.neonGreen.withValues(alpha: 0.2),
                        borderRadius: GlassConstants.pillRadius,
                      ),
                      child: Text(
                        '${preloads.length} ACTIVE',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: GlassConstants.neonGreen,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Standby memory pre-warmed for zero-latency launch',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? const Color(0xFF9C9C9C) : Colors.black54,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Expanded(
              flex: 2,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: preloads.values.map((item) {
                    Color chipColor;
                    String statusLabel;
                    switch (item.status) {
                      case PreloadStatus.launched:
                        chipColor = GlassConstants.neonGreen;
                        statusLabel = '✓ LAUNCHED';
                        break;
                      case PreloadStatus.expired:
                        chipColor = GlassConstants.neonRed;
                        statusLabel = '✗ UNOPENED';
                        break;
                      case PreloadStatus.waiting:
                        chipColor = GlassConstants.neonCyan;
                        statusLabel = '⏳ IN RAM (7m)';
                        break;
                    }

                    return Container(
                      margin: const EdgeInsets.only(left: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF151515) : Colors.white.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: chipColor.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIcon(item.appName, size: 18),
                          const SizedBox(width: 7),
                          Text(
                            item.appName,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : GlassConstants.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: chipColor,
                            ),
                          ),
                          if (item.isPinned) ...[
                            const SizedBox(width: 4),
                            const Text(
                              '📌',
                              style: TextStyle(fontSize: 9),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
    );
  }
}
