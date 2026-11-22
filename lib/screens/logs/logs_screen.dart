// ============================================================
//  screens/logs/logs_screen.dart
//  Module 4 – Behavioral Logs & Telemetry Viewer
//  Displays full context snapshots recorded by ZARI background
//  collector and SQLite/CSV telemetry engine.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/glass_constants.dart';
import '../../models/context_snapshot.dart';
import '../../models/ram_metrics.dart';
import '../../services/context_collector_service.dart';
import '../../services/firebase_service.dart';
import '../../widgets/glass_card.dart';
import '../../core/motion/motion.dart';

// ── Provider that loads all snapshots ─────────────────────────
final _snapshotsProvider =
    FutureProvider.autoDispose<List<ContextSnapshot>>((ref) async {
  final svc = ref.read(firebaseServiceProvider);
  final uid = svc.currentUser?.uid;
  return ContextCollectorService.instance.loadAllSnapshots(userId: uid);
});

class LogsScreen extends ConsumerStatefulWidget {
  const LogsScreen({super.key});

  @override
  ConsumerState<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends ConsumerState<LogsScreen> {
  String _searchQuery = '';
  int _activeTab = 0; // 0: All, 1: High RAM (>70%), 2: On Battery, 3: Office WiFi

  @override
  Widget build(BuildContext context) {
    final snapshotsAsync = ref.watch(_snapshotsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Entrance(
      id: 'logs',
      child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ─────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: GlassConstants.violetGradient,
                  borderRadius: GlassConstants.smallRadius,
                  boxShadow: GlassConstants.accentShadow,
                ),
                child: const Icon(Icons.receipt_long_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('BEHAVIORAL LOGS',
                      style: theme.textTheme.headlineLarge
                          ?.copyWith(letterSpacing: 4)),
                  Text('Context snapshots & telemetry recorded by ZARI',
                      style: theme.textTheme.bodyMedium),
                ],
              ),
              const Spacer(),
              // Force snapshot button
              OutlinedButton.icon(
                onPressed: () async {
                  final svc = ref.read(firebaseServiceProvider);
                  final uid = svc.currentUser?.uid ?? 'local_user';
                  final snap = await ContextCollectorService.instance.captureNow(userId: uid);
                  ref.invalidate(_snapshotsProvider);
                  if (context.mounted) {
                    final appCount = snap?.foregroundApps.length ?? 0;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: isDark ? const Color(0xFF1E2139) : GlassConstants.cardBackground,
                        content: Text(
                          snap != null
                              ? 'Live snapshot captured! ($appCount active apps recorded)'
                              : 'Captured new live context snapshot!',
                          style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: GlassConstants.neonCyan,
                          ),
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.camera_alt_outlined, size: 16),
                label: const Text('CAPTURE NOW',
                    style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: GlassConstants.neonCyan,
                  side: const BorderSide(color: GlassConstants.neonCyan),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: GlassConstants.smallRadius),
                ),
              ),
              const SizedBox(width: 10),
              // CSV Path / Export button
              OutlinedButton.icon(
                onPressed: () async {
                  final file = await ContextCollectorService.csvFile;
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: isDark ? const Color(0xFF1E2139) : GlassConstants.cardBackground,
                        content: Text(
                          'CSV Path: ${file.path}',
                          style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 12,
                            color: GlassConstants.neonGreen,
                          ),
                        ),
                        action: SnackBarAction(
                          label: 'COPY',
                          textColor: GlassConstants.neonCyan,
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: file.path));
                          },
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.file_download_outlined, size: 16),
                label: const Text('CSV FILE',
                    style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: GlassConstants.neonGreen,
                  side: const BorderSide(color: GlassConstants.neonGreen),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: GlassConstants.smallRadius),
                ),
              ),
              const SizedBox(width: 10),
              // Refresh button
              IconButton(
                onPressed: () => ref.invalidate(_snapshotsProvider),
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh snapshots',
                style: IconButton.styleFrom(
                  backgroundColor: isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill,
                  foregroundColor: GlassConstants.neonCyan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Stats bar ──────────────────────────────────────
          snapshotsAsync.whenOrNull(
            data: (snapshots) => snapshots.isNotEmpty
                ? _SnapshotsStatsBar(snapshots: snapshots, isDark: isDark)
                : const SizedBox.shrink(),
          ) ?? const SizedBox.shrink(),

          const SizedBox(height: 16),

          // ── Search & Filter Controls ───────────────────────
          Row(
            children: [
              // Search text box
              Expanded(
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0B0D10) : GlassConstants.inputBackground,
                    borderRadius: GlassConstants.smallRadius,
                    border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
                  ),
                  child: TextField(
                    onChanged: (val) => setState(() => _searchQuery = val),
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 12,
                      color: isDark ? const Color(0xFFE6E8EB) : GlassConstants.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search by app name, WiFi SSID, or session ID...',
                      hintStyle: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 12,
                        color: isDark ? const Color(0xFF8A929E) : Colors.grey,
                      ),
                      prefixIcon: Icon(Icons.search_rounded, size: 18, color: isDark ? const Color(0xFF8A929E) : Colors.grey),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Filter chips
              _FilterChipTab(
                label: 'All',
                index: 0,
                activeTab: _activeTab,
                onTap: () => setState(() => _activeTab = 0),
              ),
              const SizedBox(width: 8),
              _FilterChipTab(
                label: 'High RAM (>70%)',
                index: 1,
                activeTab: _activeTab,
                onTap: () => setState(() => _activeTab = 1),
              ),
              const SizedBox(width: 8),
              _FilterChipTab(
                label: 'On Battery',
                index: 2,
                activeTab: _activeTab,
                onTap: () => setState(() => _activeTab = 2),
              ),
              const SizedBox(width: 8),
              _FilterChipTab(
                label: 'Office WiFi',
                index: 3,
                activeTab: _activeTab,
                onTap: () => setState(() => _activeTab = 3),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Snapshots list ──────────────────────────────────
          Expanded(
            child: snapshotsAsync.when(
              // Placeholder rows shaped like the real cards.
              loading: () => Column(
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    const Skeleton(height: 96, radius: 12),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
              error: (e, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 48, color: GlassConstants.neonRed),
                    const SizedBox(height: 16),
                    Text('Error loading snapshots',
                        style: theme.textTheme.headlineMedium
                            ?.copyWith(color: GlassConstants.neonRed)),
                    const SizedBox(height: 8),
                    Text(e.toString(),
                        style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11,
                            color: GlassConstants.neonRed)),
                  ],
                ),
              ),
              data: (snapshots) {
                // Apply filters
                final filtered = snapshots.where((s) {
                  // Search query filter
                  if (_searchQuery.isNotEmpty) {
                    final q = _searchQuery.toLowerCase();
                    final appMatch =
                        s.foregroundApps.any((a) => a.toLowerCase().contains(q));
                    final ssidMatch =
                        s.wifiSsid?.toLowerCase().contains(q) ?? false;
                    final sessionMatch =
                        s.loginSessionId.toLowerCase().contains(q);
                    if (!appMatch && !ssidMatch && !sessionMatch) return false;
                  }

                  // Tab filter
                  if (_activeTab == 1 && s.ramUsagePercent <= 70) return false;
                  if (_activeTab == 2 && s.isCharging) return false;
                  if (_activeTab == 3 && !s.isOfficeNetwork) return false;

                  return true;
                }).toList();

                // A filter or search change cross-fades the list.
                return AnimatedSwitcher(
                  duration: Motion.of(context, Motion.panel),
                  child: filtered.isEmpty
                      ? _EmptyLogsState(key: const ValueKey('empty'), isDark: isDark)
                      : ListView.separated(
                          key: ValueKey('$_activeTab|$_searchQuery'),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final card = _SnapshotCard(snapshot: filtered[i], isDark: isDark);
                            // Only the first screen of rows slides in (a new snapshot arrives at the top);
                            // rows reached by scrolling are already at rest.
                            return i < 8
                                ? Entrance(id: 'log:${filtered[i].capturedAt.millisecondsSinceEpoch}', index: i, child: card)
                                : card;
                          },
                        ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ── Stats Summary Bar ─────────────────────────────────────────
class _SnapshotsStatsBar extends StatelessWidget {
  final List<ContextSnapshot> snapshots;
  final bool isDark;
  const _SnapshotsStatsBar({required this.snapshots, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final total = snapshots.length;
    final avgRam = snapshots.isNotEmpty
        ? snapshots.map((s) => s.ramUsagePercent).reduce((a, b) => a + b) /
            total
        : 0.0;
    final officeCount = snapshots.where((s) => s.isOfficeNetwork).length;
    final latest = snapshots.isNotEmpty ? snapshots.first.capturedAt : null;
    final timeStr =
        latest != null ? DateFormat('HH:mm:ss').format(latest) : 'N/A';

    return Row(
      children: [
        _StatChip(
          icon: Icons.storage_rounded,
          label: 'TOTAL SNAPSHOTS',
          value: '$total',
          color: GlassConstants.neonCyan,
        ),
        const SizedBox(width: 12),
        _StatChip(
          icon: Icons.access_time_rounded,
          label: 'LATEST',
          value: timeStr,
          color: GlassConstants.neonViolet,
        ),
        const SizedBox(width: 12),
        _StatChip(
          icon: Icons.memory_rounded,
          label: 'AVG RAM',
          value: '${avgRam.toStringAsFixed(1)}%',
          color: avgRam > 75
              ? GlassConstants.neonAmber
              : GlassConstants.neonGreen,
        ),
        const SizedBox(width: 12),
        _StatChip(
          icon: Icons.business_rounded,
          label: 'OFFICE SESSIONS',
          value: '$officeCount',
          color: GlassConstants.neonCyan,
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Text('$label  ',
              style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 9,
                  color: color.withValues(alpha: 0.7))),
          AnimatedNumber(value,
              duration: Motion.chart,
              style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color)),
        ],
      ),
    );
  }
}

// ── Filter Chip Tab ───────────────────────────────────────────
class _FilterChipTab extends StatelessWidget {
  final String label;
  final int index;
  final int activeTab;
  final VoidCallback onTap;

  const _FilterChipTab({
    required this.label,
    required this.index,
    required this.activeTab,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = index == activeTab;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: GlassConstants.pillRadius,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? GlassConstants.neonCyan.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(
            color: isSelected
                ? GlassConstants.neonCyan
                : (isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? GlassConstants.neonCyan
                : (isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted),
          ),
        ),
      ),
    );
  }
}

// ── Empty State ───────────────────────────────────────────────
class _EmptyLogsState extends StatelessWidget {
  final bool isDark;
  const _EmptyLogsState({super.key, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: GlassConstants.neonViolet.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.receipt_long_rounded,
                size: 48, color: GlassConstants.neonViolet),
          ),
          const SizedBox(height: 24),
          Text('NO MATCHING LOGS',
              style: theme.textTheme.headlineMedium
                  ?.copyWith(color: GlassConstants.neonViolet, letterSpacing: 4)),
          const SizedBox(height: 12),
          Text(
            'ZARI continuously records context snapshots every few minutes.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Click "CAPTURE NOW" above to trigger an immediate snapshot.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF12151A) : GlassConstants.cyanFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderPrimary),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 14, color: GlassConstants.neonCyan),
                SizedBox(width: 8),
                Text(
                  'Snapshots are logged to SQLite and Documents\\ZARI_Data\\context_snapshots.csv.',
                  style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 10,
                      color: GlassConstants.neonCyan),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Snapshot Card ─────────────────────────────────────────────
class _SnapshotCard extends StatefulWidget {
  final ContextSnapshot snapshot;
  final bool isDark;
  const _SnapshotCard({required this.snapshot, required this.isDark});

  @override
  State<_SnapshotCard> createState() => _SnapshotCardState();
}

class _SnapshotCardState extends State<_SnapshotCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fmt = DateFormat('dd MMM yyyy  •  HH:mm:ss');
    final dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayStr = (s.dayOfWeek >= 1 && s.dayOfWeek <= 7)
        ? dayNames[s.dayOfWeek - 1]
        : 'Day ${s.dayOfWeek}';

    final ramColor = s.ramUsagePercent > 80
        ? GlassConstants.neonRed
        : (s.ramUsagePercent > 65
            ? GlassConstants.neonAmber
            : GlassConstants.neonCyan);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: _hovered
              ? (isDark ? Colors.white.withValues(alpha: 0.04) : GlassConstants.violetFill)
              : Colors.transparent,
          borderRadius: GlassConstants.smallRadius,
        ),
        child: GlassCard(
          padding: const EdgeInsets.all(16),
          borderColor:
              _hovered ? GlassConstants.borderPrimary : GlassConstants.borderWeak,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Time, Day badge, Weekend/Weekday badge
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: isDark ? GlassConstants.neonViolet.withValues(alpha: 0.15) : GlassConstants.violetFill,
                      borderRadius: GlassConstants.smallRadius,
                    ),
                    child: const Icon(
                      Icons.history_rounded,
                      size: 16,
                      color: GlassConstants.neonViolet,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fmt.format(s.capturedAt),
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: GlassConstants.neonViolet,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            '$dayStr (${s.isWeekend ? "Weekend" : "Weekday"})  •  Hour ${s.hourOfDay.toString().padLeft(2, '0')}:00',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10,
                              color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted,
                            ),
                          ),
                          if (s.isOfficeNetwork) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill,
                                borderRadius: GlassConstants.pillRadius,
                              ),
                              child: const Text(
                                'OFFICE',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 8,
                                  fontWeight: FontWeight.w700,
                                  color: GlassConstants.neonCyan,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  const Spacer(),
                  // User / Source tag
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: s.userId == 'background'
                          ? (isDark ? GlassConstants.neonViolet.withValues(alpha: 0.15) : GlassConstants.violetFill)
                          : (isDark ? GlassConstants.neonGreen.withValues(alpha: 0.15) : GlassConstants.greenFill),
                      borderRadius: GlassConstants.pillRadius,
                    ),
                    child: Text(
                      s.userId == 'background' ? 'BACKGROUND' : 'LIVE AGENT',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: s.userId == 'background'
                            ? GlassConstants.neonViolet
                            : GlassConstants.neonGreen,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Middle Row: Telemetry metric chips
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // RAM usage
                  _MetricBadge(
                    icon: Icons.memory_rounded,
                    label:
                        'RAM: ${s.ramUsagePercent.toStringAsFixed(1)}% (${s.ramUsedGb.toStringAsFixed(1)} / ${s.ramTotalGb.toStringAsFixed(1)} GB)',
                    color: ramColor,
                  ),
                  // Battery
                  _MetricBadge(
                    icon: s.isCharging
                        ? Icons.battery_charging_full_rounded
                        : Icons.battery_std_rounded,
                    label:
                        '${s.batteryPercent.toStringAsFixed(0)}%${s.isCharging ? " ⚡" : ""}',
                    color: s.batteryPercent > 20
                        ? GlassConstants.neonGreen
                        : GlassConstants.neonRed,
                  ),
                  // CPU Temp
                  if (s.cpuTemperatureCelsius != null)
                    _MetricBadge(
                      icon: Icons.thermostat_rounded,
                      label: '${s.cpuTemperatureCelsius!.toStringAsFixed(1)}°C',
                      color: s.cpuTemperatureCelsius! > 70
                          ? GlassConstants.neonRed
                          : GlassConstants.neonAmber,
                    ),
                  // WiFi
                  _MetricBadge(
                    icon: s.wifiConnected
                        ? Icons.wifi_rounded
                        : Icons.wifi_off_rounded,
                    label: s.wifiConnected
                        ? '${s.wifiSsid ?? "Connected"} (${s.wifiSignalDbm ?? 0} dBm)'
                        : 'Offline',
                    color: s.wifiConnected
                        ? GlassConstants.neonCyan
                        : Colors.grey,
                  ),
                  // Bluetooth
                  _MetricBadge(
                    icon: Icons.bluetooth_rounded,
                    label: s.bluetoothEnabled
                        ? '${s.bluetoothDeviceCount} BT Devs'
                        : 'BT Off',
                    color: s.bluetoothEnabled
                        ? GlassConstants.neonViolet
                        : Colors.grey,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Bottom Row: Foreground applications
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4, right: 8),
                    child: Text(
                      'APPS:',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: s.foregroundApps.isEmpty
                        ? Text(
                            'No active foreground apps captured',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted,
                            ),
                          )
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: s.foregroundApps.map((app) {
                              final friendly = ProcessInfo.getFriendlyName(app);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF12151A) : GlassConstants.cyanFill,
                                  borderRadius: GlassConstants.smallRadius,
                                  border: Border.all(
                                      color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.apps_rounded,
                                      size: 11,
                                      color: GlassConstants.neonCyan,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      friendly,
                                      style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Small metric badge ────────────────────────────────────────
class _MetricBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _MetricBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
