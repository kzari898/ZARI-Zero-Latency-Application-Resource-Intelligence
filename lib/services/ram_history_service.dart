// ============================================================
//  services/ram_history_service.dart
//  RAM usage history for the dashboard chart.
//
//  The chart used to add a point every time the dashboard widget rebuilt:
//  several identical points per poll (flat steps), none while another screen
//  was open, and the history restarted from zero on every visit. This keeps
//  ONE sample per system-monitor poll (~3 s) for the last 6 minutes, app-wide.
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'system_monitor.dart';

class RamSample {
  final DateTime at;
  final double usagePercent;
  final double? usedGb, totalGb;
  const RamSample(this.at, this.usagePercent, {this.usedGb, this.totalGb});
}

class RamHistoryNotifier extends Notifier<List<RamSample>> {
  static const Duration window = Duration(minutes: 6);
  static const Duration minGap = Duration(milliseconds: 2500);

  @override
  List<RamSample> build() {
    ref.listen(systemMonitorProvider, (_, next) {
      final m = next.ramMetrics;
      if (m != null) add(RamSample(DateTime.now(), m.usagePercent, usedGb: m.usedGb, totalGb: m.totalGb));
    }, fireImmediately: true);
    return const [];
  }

  /// Adds a sample (ignores repeats closer than [minGap]) and drops samples older than [window].
  void add(RamSample s) {
    if (state.isNotEmpty && s.at.difference(state.last.at) < minGap) return;
    final cutoff = s.at.subtract(window);
    state = [...state.where((x) => x.at.isAfter(cutoff)), s];
  }
}

final ramHistoryProvider = NotifierProvider<RamHistoryNotifier, List<RamSample>>(RamHistoryNotifier.new);

/// Y-axis range for the RAM chart: always at least a 10-point span around the
/// data (so a steady 45% line sits mid-chart instead of being stretched into
/// noise or squashed flat), rounded to multiples of 5 and kept inside 0..100.
({double min, double max}) ramChartRange(Iterable<double> values) {
  if (values.isEmpty) return (min: 0, max: 100);
  final lo = values.reduce((a, b) => a < b ? a : b);
  final hi = values.reduce((a, b) => a > b ? a : b);
  final mid = (lo + hi) / 2;
  final span = ((hi - lo) * 1.6).clamp(10.0, 100.0);
  var min = ((mid - span / 2) / 5).floorToDouble() * 5;
  var max = ((mid + span / 2) / 5).ceilToDouble() * 5;
  if (min < 0) { max -= min; min = 0; }
  if (max > 100) { min -= max - 100; max = 100; }
  return (min: min.clamp(0, 100).toDouble(), max: max.clamp(0, 100).toDouble());
}
