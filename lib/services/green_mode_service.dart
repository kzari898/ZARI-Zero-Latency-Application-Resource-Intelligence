// services/green_mode_service.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_prefs_service.dart';
import 'sqlite_service.dart';

final greenModeProvider =
    NotifierProvider<GreenModeNotifier, bool>(GreenModeNotifier.new);

class GreenModeNotifier extends Notifier<bool> {
  static const _key          = 'green_mode';
  static const _startKey     = 'green_mode_session_start';
  static const _totalMinKey  = 'green_mode_total_minutes';
  static const _todayDateKey = 'green_mode_today_date';
  static const _todayMinKey  = 'green_mode_today_minutes';

  @override
  bool build() {
    // One Green Mode switch drives the app and the background engine.
    listenSelf((_, __) => AppPrefsNotifier.republish());
    _loadFromDb();
    return false;
  }

  Future<void> _loadFromDb() async {
    final raw = await DatabaseHelper.instance.getSetting(_key);
    final isOn = raw == '1';
    if (isOn != state) state = isOn;
  }

  Future<void> toggle() async {
    final next = !state;
    final db = DatabaseHelper.instance;
    if (next) {
      // Record session start
      await db.setSetting(_startKey, DateTime.now().millisecondsSinceEpoch.toString());
    } else {
      // Calculate elapsed and accumulate
      final startRaw = await db.getSetting(_startKey);
      if (startRaw != null) {
        final start   = DateTime.fromMillisecondsSinceEpoch(int.parse(startRaw));
        final elapsed = DateTime.now().difference(start).inMinutes;
        if (elapsed > 0) {
          final totalRaw = await db.getSetting(_totalMinKey);
          final total    = int.tryParse(totalRaw ?? '0') ?? 0;
          await db.setSetting(_totalMinKey, (total + elapsed).toString());

          // Today's tracking
          final today     = DateTime.now();
          final dateStr   = '${today.year}-${today.month}-${today.day}';
          final savedDate = await db.getSetting(_todayDateKey);
          if (savedDate == dateStr) {
            final todayRaw = await db.getSetting(_todayMinKey);
            final todayMin = int.tryParse(todayRaw ?? '0') ?? 0;
            await db.setSetting(_todayMinKey, (todayMin + elapsed).toString());
          } else {
            await db.setSetting(_todayDateKey, dateStr);
            await db.setSetting(_todayMinKey, elapsed.toString());
          }
        }
      }
    }
    state = next;
    await db.setSetting(_key, next ? '1' : '0');
  }

  Duration get pollInterval =>
      state ? const Duration(seconds: 15) : const Duration(seconds: 3);

  Future<GreenStats> loadStats() async {
    final db       = DatabaseHelper.instance;
    final totalRaw = await db.getSetting(_totalMinKey);
    final total    = int.tryParse(totalRaw ?? '0') ?? 0;

    final today   = DateTime.now();
    final dateStr = '${today.year}-${today.month}-${today.day}';
    final savedDate = await db.getSetting(_todayDateKey);
    int todayMin = 0;
    if (savedDate == dateStr) {
      todayMin = int.tryParse(await db.getSetting(_todayMinKey) ?? '0') ?? 0;
    }
    // Add current session if active
    if (state) {
      final startRaw = await db.getSetting(_startKey);
      if (startRaw != null) {
        final start   = DateTime.fromMillisecondsSinceEpoch(int.parse(startRaw));
        final elapsed = DateTime.now().difference(start).inMinutes;
        todayMin += elapsed;
      }
    }
    return GreenStats(totalMinutes: total, todayMinutes: todayMin);
  }
}

class GreenStats {
  final int totalMinutes;
  final int todayMinutes;
  const GreenStats({required this.totalMinutes, required this.todayMinutes});

  List<GreenBadge> get unlockedBadges {
    final badges = <GreenBadge>[];
    if (totalMinutes >= 1)   badges.add(const GreenBadge('🌱', 'Eco Starter',     'First green session'));
    if (totalMinutes >= 60)  badges.add(const GreenBadge('⚡', 'Power Saver',     '1 hour total'));
    if (totalMinutes >= 300) badges.add(const GreenBadge('🌿', 'Green Advocate',  '5 hours total'));
    if (totalMinutes >= 600) badges.add(const GreenBadge('🌍', 'Green Champion',  '10 hours total'));
    return badges;
  }
}

class GreenBadge {
  final String emoji, name, desc;
  const GreenBadge(this.emoji, this.name, this.desc);
}
