// ============================================================
//  models/behavioral_log.dart
//  Raw log entry stored in SQLite and synced to Firebase.
// ============================================================

import 'package:equatable/equatable.dart';

class BehavioralLog extends Equatable {
  final String id;
  final String userId;
  final String eventType;    // e.g. 'app_launch', 'ram_clear'
  final Map<String, dynamic> payload;
  final DateTime occurredAt;
  final bool syncedToCloud;

  const BehavioralLog({
    required this.id,
    required this.userId,
    required this.eventType,
    required this.payload,
    required this.occurredAt,
    this.syncedToCloud = false,
  });

  BehavioralLog markSynced() => BehavioralLog(
    id: id,
    userId: userId,
    eventType: eventType,
    payload: payload,
    occurredAt: occurredAt,
    syncedToCloud: true,
  );

  factory BehavioralLog.fromMap(Map<String, dynamic> m) => BehavioralLog(
    id: m['id'] as String,
    userId: m['user_id'] as String,
    eventType: m['event_type'] as String,
    payload: Map<String, dynamic>.from(
      (m['payload'] is String
          ? {}
          : m['payload'] as Map? ?? {}),
    ),
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
      m['occurred_at'] as int,
    ),
    syncedToCloud: (m['synced_to_cloud'] as int? ?? 0) == 1,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'user_id': userId,
    'event_type': eventType,
    'payload': payload.toString(),
    'occurred_at': occurredAt.millisecondsSinceEpoch,
    'synced_to_cloud': syncedToCloud ? 1 : 0,
  };

  @override
  List<Object?> get props => [id, userId, eventType, occurredAt];
}
