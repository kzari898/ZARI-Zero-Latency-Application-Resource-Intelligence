// ============================================================
//  models/context_vector.dart
//  Raw context snapshot → engineered feature vector for TFLite
// ============================================================

import 'dart:typed_data';
import 'package:equatable/equatable.dart';

/// Raw context captured from device sensors & environment.
class RawContextSnapshot extends Equatable {
  final DateTime capturedAt;
  final bool wifiConnected;
  final String? wifiSsid;
  final int? wifiSignalDbm;
  final bool bluetoothEnabled;
  final int bluetoothConnectedDevices;
  final double batteryPercent;
  final bool isCharging;
  final double? temperatureCelsius;
  final double ramUsagePercent;
  final int activeAppCount;

  const RawContextSnapshot({
    required this.capturedAt,
    required this.wifiConnected,
    this.wifiSsid,
    this.wifiSignalDbm,
    required this.bluetoothEnabled,
    required this.bluetoothConnectedDevices,
    required this.batteryPercent,
    required this.isCharging,
    this.temperatureCelsius,
    required this.ramUsagePercent,
    required this.activeAppCount,
  });

  @override
  List<Object?> get props => [capturedAt, wifiConnected, ramUsagePercent];
}

/// Post-engineering float vector ready for TFLite input tensor.
class ContextVector extends Equatable {
  /// 12-element feature vector (see FeatureEngineeringEngine docs).
  final Float32List features;
  final DateTime engineeredAt;
  final String vectorId;

  const ContextVector({
    required this.features,
    required this.engineeredAt,
    required this.vectorId,
  });

  /// Feature indices – keeps engineering & inference in sync.
  static const int kHourOfDay        = 0;   // [0, 1] normalised
  static const int kDayOfWeek        = 1;   // [0, 1] normalised
  static const int kIsWeekend        = 2;   // 0 or 1
  static const int kWifiConnected    = 3;   // 0 or 1
  static const int kWifiSignalNorm   = 4;   // [-1, 1] → [0, 1]
  static const int kBtEnabled        = 5;   // 0 or 1
  static const int kBtDeviceCount    = 6;   // normalised by 10
  static const int kBatteryNorm      = 7;   // [0, 1]
  static const int kIsCharging       = 8;   // 0 or 1
  static const int kTempNorm         = 9;   // [0, 100°C] → [0, 1]
  static const int kRamUsageNorm     = 10;  // [0, 1]
  static const int kActiveAppNorm    = 11;  // normalised by 50

  @override
  List<Object?> get props => [vectorId, engineeredAt];
}

/// Inference result from TFLite model.
class InferencePrediction extends Equatable {
  final String predictedAppName;
  final double confidenceScore;      // 0.0 – 1.0
  final bool shouldPreload;          // confidence > 0.85
  final List<AppProbability> topK;   // top-5 ranked predictions
  final DateTime predictedAt;

  const InferencePrediction({
    required this.predictedAppName,
    required this.confidenceScore,
    required this.shouldPreload,
    required this.topK,
    required this.predictedAt,
  });

  String get confidenceLabel =>
      '${(confidenceScore * 100).toStringAsFixed(1)}%';

  @override
  List<Object?> get props => [predictedAppName, confidenceScore, predictedAt];
}

class AppProbability extends Equatable {
  final String appName;
  final double probability;

  const AppProbability({required this.appName, required this.probability});

  @override
  List<Object?> get props => [appName, probability];
}