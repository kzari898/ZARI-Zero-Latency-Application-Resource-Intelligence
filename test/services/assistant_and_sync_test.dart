// ============================================================
//  test/services/assistant_and_sync_test.dart
//  Tests for Multilingual Assistant offline semantic matching,
//  Chat history, and CloudSyncManager state transitions.
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:zari/services/assistant_service.dart';
import 'package:zari/services/cloud_sync_manager.dart';

void main() {
  group('ZARI Intelligent Assistant Tests', () {
    test('ChatMessage model creates default timestamp and unique id', () {
      final msg = ChatMessage(text: 'Hello ZARI', isUser: true);
      expect(msg.text, 'Hello ZARI');
      expect(msg.isUser, true);
      expect(msg.id.isNotEmpty, true);
      expect(msg.isError, false);
      expect(msg.isOfflineFallback, false);
    });

    test('AssistantState copyWith updates messages and flags', () {
      const state = AssistantState();
      expect(state.messages.isEmpty, true);
      expect(state.isTyping, false);

      final msg = ChatMessage(text: 'Test', isUser: true);
      final updated = state.copyWith(
        messages: [msg],
        isTyping: true,
        isOffline: true,
      );

      expect(updated.messages.length, 1);
      expect(updated.isTyping, true);
      expect(updated.isOffline, true);
    });
  });

  group('CloudSyncManager State Tests', () {
    test('CloudSyncState initializes with default values', () {
      const state = CloudSyncState();
      expect(state.status, SyncStatus.synced);
      expect(state.isOnline, true);
      expect(state.unsyncedLogsCount, 0);
      expect(state.unsyncedSnapshotsCount, 0);
      expect(state.totalUnsynced, 0);
    });

    test('CloudSyncState totalUnsynced calculates sum correctly', () {
      final state = const CloudSyncState().copyWith(
        unsyncedLogsCount: 5,
        unsyncedSnapshotsCount: 12,
        status: SyncStatus.pausedOffline,
        isOnline: false,
      );

      expect(state.totalUnsynced, 17);
      expect(state.isOnline, false);
      expect(state.status, SyncStatus.pausedOffline);
    });
  });
}
