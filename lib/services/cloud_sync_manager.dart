// ============================================================
//  services/cloud_sync_manager.dart
//  Reactive CloudSyncManager – Monitors connectivity, pauses sync
//  gracefully when offline, and automatically recovers & pushes
//  unsynced local SQLite records (logs & snapshots) to Firestore
//  upon internet reconnection, displaying 5-second readable status.
// ============================================================

import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_prefs_service.dart';
import 'firebase_service.dart';
import 'sqlite_service.dart';

enum SyncStatus {
  synced,
  syncing,
  pausedOffline,
  error,
}

class CloudSyncState {
  final SyncStatus status;
  final bool isOnline;
  final int unsyncedLogsCount;
  final int unsyncedSnapshotsCount;
  final DateTime? lastSyncTime;
  final String? lastMessage;
  final bool showSyncNotification;

  const CloudSyncState({
    this.status = SyncStatus.synced,
    this.isOnline = true,
    this.unsyncedLogsCount = 0,
    this.unsyncedSnapshotsCount = 0,
    this.lastSyncTime,
    this.lastMessage,
    this.showSyncNotification = false,
  });

  int get totalUnsynced => unsyncedLogsCount + unsyncedSnapshotsCount;

  CloudSyncState copyWith({
    SyncStatus? status,
    bool? isOnline,
    int? unsyncedLogsCount,
    int? unsyncedSnapshotsCount,
    DateTime? lastSyncTime,
    String? lastMessage,
    bool? showSyncNotification,
  }) {
    return CloudSyncState(
      status: status ?? this.status,
      isOnline: isOnline ?? this.isOnline,
      unsyncedLogsCount: unsyncedLogsCount ?? this.unsyncedLogsCount,
      unsyncedSnapshotsCount:
          unsyncedSnapshotsCount ?? this.unsyncedSnapshotsCount,
      lastSyncTime: lastSyncTime ?? this.lastSyncTime,
      lastMessage: lastMessage ?? this.lastMessage,
      showSyncNotification:
          showSyncNotification ?? this.showSyncNotification,
    );
  }
}

final cloudSyncProvider =
    NotifierProvider<CloudSyncNotifier, CloudSyncState>(CloudSyncNotifier.new);

class CloudSyncNotifier extends Notifier<CloudSyncState> {
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  Timer? _periodicCheckTimer;
  Timer? _notificationDismissTimer;
  bool _wasOffline = false;

  @override
  CloudSyncState build() {
    _init();
    ref.onDispose(() {
      _connSub?.cancel();
      _periodicCheckTimer?.cancel();
      _notificationDismissTimer?.cancel();
    });
    return const CloudSyncState();
  }

  void _init() {
    // 1. Initial connectivity check
    Connectivity().checkConnectivity().then((results) {
      final isOnline = results.any((r) => r != ConnectivityResult.none);
      _updateOnlineState(isOnline);
      if (isOnline) {
        _autoSync();
      }
    }).catchError((e) {
      debugPrint('[CloudSyncManager] Connectivity init error: $e');
    });

    // 2. Listen to network changes
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final isOnline = results.any((r) => r != ConnectivityResult.none);
      _updateOnlineState(isOnline);

      if (isOnline && _wasOffline) {
        debugPrint('[CloudSyncManager] Network restored! Initiating auto-recovery sync...');
        _wasOffline = false;
        _autoSync();
      } else if (!isOnline) {
        _wasOffline = true;
      }
    });

    // 3. Periodic counter update for pending records
    _periodicCheckTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _refreshPendingCounts();
    });
  }

  void _updateOnlineState(bool isOnline) {
    state = state.copyWith(
      isOnline: isOnline,
      status: isOnline
          ? (state.status == SyncStatus.pausedOffline ? SyncStatus.synced : state.status)
          : SyncStatus.pausedOffline,
      lastMessage: isOnline
          ? 'Network reconnected • Online'
          : 'Network disconnected • Cloud sync paused (Offline Mode)',
    );
    _refreshPendingCounts();
  }

  Future<void> _refreshPendingCounts() async {
    try {
      final auth = ref.read(firebaseServiceProvider).currentUser;
      final userId = auth?.uid ?? 'guest';
      final unsyncedLogs =
          await DatabaseHelper.instance.getUnsyncedLogs(userId);
      final unsyncedSnaps =
          await DatabaseHelper.instance.getUnsyncedSnapshots(userId);

      state = state.copyWith(
        unsyncedLogsCount: unsyncedLogs.length,
        unsyncedSnapshotsCount: unsyncedSnaps.length,
      );
    } catch (e) {
      debugPrint('[CloudSyncManager] Error fetching pending counts: $e');
    }
  }

  void dismissNotification() {
    _notificationDismissTimer?.cancel();
    state = state.copyWith(showSyncNotification: false);
  }

  void _trigger5SecNotification(String message) {
    _notificationDismissTimer?.cancel();
    state = state.copyWith(
      showSyncNotification: true,
      lastMessage: message,
    );
    _notificationDismissTimer = Timer(const Duration(seconds: 5), () {
      state = state.copyWith(showSyncNotification: false);
    });
  }

  /// Automatic syncs follow Settings → Auto Cloud Sync; the manual "sync now" always runs.
  Future<void> _autoSync() async {
    try {
      if (!(await ref.read(appPrefsProvider.future)).autoCloudSync) return;
    } catch (e) {
      debugPrint('[CloudSyncManager] Could not read Auto Cloud Sync, syncing anyway: $e');
    }
    await syncPendingData();
  }

  /// Trigger full background recovery sync to Firebase Firestore
  Future<void> syncPendingData() async {
    if (!state.isOnline) {
      state = state.copyWith(
        status: SyncStatus.pausedOffline,
      );
      _trigger5SecNotification('Cloud sync paused: Device is offline');
      return;
    }

    final firebase = ref.read(firebaseServiceProvider);
    final user = firebase.currentUser;
    if (user == null) {
      state = state.copyWith(
        status: SyncStatus.synced,
      );
      return;
    }

    state = state.copyWith(
      status: SyncStatus.syncing,
      lastMessage: 'Syncing pending records to Firestore...',
      showSyncNotification: true,
    );

    try {
      final logReport = await firebase.syncBehavioralLogs(user.uid);
      final snapReport = await firebase.syncContextSnapshots(user.uid);

      final totalPushed = logReport.pushed + snapReport.pushed;
      final totalMerged = logReport.merged + snapReport.merged;

      await _refreshPendingCounts();

      state = state.copyWith(
        status: SyncStatus.synced,
        lastSyncTime: DateTime.now(),
      );

      final reportMsg = totalPushed > 0 || totalMerged > 0
          ? 'Cloud Sync Complete: Recovered & synced $totalPushed records ($totalMerged updated)'
          : 'Cloud Sync Complete: All data up to date with Firestore';

      debugPrint('[CloudSyncManager] $reportMsg');
      _trigger5SecNotification(reportMsg);
    } catch (e) {
      debugPrint('[CloudSyncManager] Sync error: $e');
      state = state.copyWith(
        status: SyncStatus.error,
      );
      _trigger5SecNotification('Cloud Sync Error: $e');
    }
  }
}
