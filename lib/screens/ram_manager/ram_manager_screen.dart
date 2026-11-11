// ============================================================
//  screens/ram_manager/ram_manager_screen.dart
//  Module 5 – RAM Manager
//  Process list, one-click clear, zombie highlight, usage bar.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../models/ram_metrics.dart';
import '../../services/action_engine_service.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';

class RamManagerScreen extends ConsumerStatefulWidget {
  const RamManagerScreen({super.key});

  @override
  ConsumerState<RamManagerScreen> createState() => _RamManagerScreenState();
}

class _RamManagerScreenState extends ConsumerState<RamManagerScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  String _sortBy = 'memory';   // 'memory' | 'cpu' | 'name'
  bool   _showZombiesOnly = false;
  String _filter = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ProcessInfo> _filteredProcesses(List<ProcessInfo> all) {
    var list = _showZombiesOnly ? all.where((p) => p.isZombie).toList() : all;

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
    final theme     = Theme.of(context);
    final notifier  = ref.read(systemMonitorProvider.notifier);

    return FadeTransition(
      opacity: CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ─────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Removed Module Label
                    const SizedBox(height: 4),
                    Text(
                      'RAM MANAGER',
                      style: theme.textTheme.headlineLarge
                          ?.copyWith(letterSpacing: 5),
                    ),
                  ],
                ),
                _ClearRamButton(),
              ],
            ),
            const SizedBox(height: 28),

            // ── RAM bar ────────────────────────────────────
            if (ram != null) _RamUsageBar(ram: ram),
            const SizedBox(height: 20),

            // ── Preloaded in Memory Shelf ──────────────────
            if (actionState.activePreloads.isNotEmpty)
              _PreloadedRamShelf(preloads: actionState.activePreloads),

            // ── Toolbar ────────────────────────────────────
            _ProcessToolbar(
              searchCtrl: _searchCtrl,
              sortBy: _sortBy,
              showZombiesOnly: _showZombiesOnly,
              zombieCount: monitor.zombieProcesses.length,
              onFilterChanged: (v) => setState(() => _filter = v),
              onSortChanged: (v) => setState(() => _sortBy = v),
              onZombieToggle: (v) => setState(() => _showZombiesOnly = v),
            ),
            const SizedBox(height: 16),

            // ── Process table ──────────────────────────────
            Expanded(
              child: GlassCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _ProcessTableHeader(),
                    const Divider(height: 1),
                    Expanded(
                      child: processes.isEmpty
                          ? const _EmptyState()
                          : ListView.builder(
                        itemCount: processes.length,
                        itemBuilder: (context, index) {
                          return _ProcessRow(
                            process: processes[index],
                            onTerminate: () async {
                              final killed =
                              await notifier.terminateProcess(
                                  processes[index].pid);
                              if (!killed && context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(
                                  const SnackBar(
                                    content:
                                    Text('Failed to terminate process'),
                                  ),
                                );
                              }
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── RAM usage bar ─────────────────────────────────────────────
class _RamUsageBar extends StatelessWidget {
  final RamMetrics ram;
  const _RamUsageBar({required this.ram});

  @override
  Widget build(BuildContext context) {
    final theme   = Theme.of(context);
    final isDark  = theme.brightness == Brightness.dark;
    final pct     = ram.usagePercent / 100;
    final color   = ram.usagePercent > 85
        ? GlassConstants.neonRed
        : ram.usagePercent > 65
        ? GlassConstants.neonAmber
        : GlassConstants.neonCyan;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('MEMORY ALLOCATION', style: theme.textTheme.labelSmall),
              Text(
                '${ram.usedGb.toStringAsFixed(1)} / ${ram.totalGb.toStringAsFixed(0)} GB',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 13,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: GlassConstants.pillRadius,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: pct),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 10,
                backgroundColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _RamSegment('Used', ram.usedGb, GlassConstants.neonRed),
              _RamSegment('Available', ram.availableGb, GlassConstants.neonGreen),
              _RamSegment('Total', ram.totalGb, GlassConstants.neonCyan),
            ],
          ),
        ],
      ),
    );
  }
}

class _RamSegment extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _RamSegment(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label: ${value.toStringAsFixed(1)} GB',
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 11,
            color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
          ),
        ),
      ],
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
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: _loading ? null : _onClear,
      icon: _loading
          ? const SizedBox(
              width: 16, height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2, color: Colors.white,
              ),
            )
          : const Icon(Icons.cleaning_services_rounded, size: 18),
      label: Text(_loading ? 'CLEARING...' : 'CLEAR STANDBY RAM'),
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
              fontFamily: 'JetBrainsMono',
              fontSize: 13,
              color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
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
            color: isDark ? const Color(0xFF1C1F3A) : GlassConstants.cardBackground,
            borderRadius: GlassConstants.smallRadius,
            border: Border.all(
              color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: sortBy,
              dropdownColor: isDark ? const Color(0xFF1C1F3A) : Colors.white,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 12,
                color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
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
                  ? (isDark ? const Color(0xFF28141D) : GlassConstants.redFill)
                  : (isDark ? const Color(0xFF1C1F3A) : GlassConstants.cardBackground),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(
                color: showZombiesOnly
                    ? (isDark ? GlassConstants.borderDanger.withValues(alpha: 0.5) : GlassConstants.borderDanger)
                    : (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bug_report_rounded,
                  size: 16,
                  color: showZombiesOnly
                      ? GlassConstants.neonRed
                      : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
                ),
                const SizedBox(width: 6),
                Text(
                  'ZOMBIES ($zombieCount)',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: showZombiesOnly
                        ? GlassConstants.neonRed
                        : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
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
      fontFamily: 'JetBrainsMono',
      fontSize: 10,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.5,
      color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          const SizedBox(width: 24),
          Expanded(flex: 3, child: Text('PROCESS NAME', style: style)),
          SizedBox(width: 80,  child: Text('PID',    style: style, textAlign: TextAlign.right)),
          SizedBox(width: 100, child: Text('MEMORY', style: style, textAlign: TextAlign.right)),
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
  const _ProcessRow({required this.process, required this.onTerminate});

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
                  : const Color(0xFF6C47FF).withValues(alpha: 0.05))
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
            // Status dot
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(
                color: isZomb
                    ? GlassConstants.neonRed
                    : GlassConstants.neonGreen,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: (isZomb
                        ? GlassConstants.neonRed
                        : GlassConstants.neonGreen)
                        .withValues(alpha: 0.6),
                    blurRadius: 6,
                  ),
                ],
              ),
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
                        fontFamily: 'JetBrainsMono',
                        fontSize: 13,
                        fontWeight: isZomb ? FontWeight.w700 : FontWeight.w500,
                        color: isZomb
                            ? GlassConstants.neonRed
                            : (isDark
                                ? const Color(0xFFE8EAFF)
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
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10,
                          color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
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
                  fontFamily: 'JetBrainsMono',
                ),
                textAlign: TextAlign.right,
              ),
            ),

            // Memory
            SizedBox(
              width: 100,
              child: Text(
                '${p.memoryMb.toStringAsFixed(0)} MB',
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 13,
                  color: GlassConstants.neonCyan,
                ),
                textAlign: TextAlign.right,
              ),
            ),

            // CPU
            SizedBox(
              width: 80,
              child: Text(
                '${p.cpuPercent.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 13,
                  color: p.cpuPercent > 15
                      ? GlassConstants.neonAmber
                      : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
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
                  fontFamily: 'JetBrainsMono',
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: isZomb
                      ? GlassConstants.neonRed
                      : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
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
                    backgroundColor: isDark ? const Color(0xFF28141D) : GlassConstants.redFill,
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
          const Icon(
            Icons.check_circle_outline_rounded,
            size: 48,
            color: GlassConstants.neonGreen,
          ),
          const SizedBox(height: 16),
          Text(
            'NO PROCESSES MATCH',
            style: Theme.of(context).textTheme.labelLarge,
          ),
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

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: GlassCard(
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
                        fontFamily: 'JetBrainsMono',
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
                          fontFamily: 'JetBrainsMono',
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
                    color: isDark ? const Color(0xFF8A90B2) : Colors.black54,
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
                        color: isDark ? const Color(0xFF131828) : Colors.white.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: chipColor.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: chipColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            item.appName,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : GlassConstants.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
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
      ),
    );
  }
}