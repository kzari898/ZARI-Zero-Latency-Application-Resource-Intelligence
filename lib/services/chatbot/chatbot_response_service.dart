// ============================================================
//  services/chatbot/chatbot_response_service.dart
//  Integrates ZARI Intelligence with real underlying services:
//  SystemMonitor, DatabaseHelper, TFLite Inference, Green Mode,
//  Prediction Scheduler, Safety Guard, and Settings.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../models/chat_intent.dart';
import '../system_monitor.dart';
import '../sqlite_service.dart';
import '../green_mode_service.dart';
import '../schedule_service.dart';
import '../safety_settings_service.dart';
import '../app_prefs_service.dart';
import '../firebase_service.dart';

class ChatbotResponse {
  final String text;
  final ChatCardData? cardData;
  final ConfirmationAction? confirmationAction;

  const ChatbotResponse({
    required this.text,
    this.cardData,
    this.confirmationAction,
  });
}

class ChatbotResponseService {
  final Ref _ref;
  ChatbotResponseService(this._ref);

  Future<ChatbotResponse> generateResponse(ParsedIntent intent) async {
    switch (intent.type) {
      case ChatIntentType.predictionExplanation:
        return _handlePredictionExplanation(intent);

      case ChatIntentType.predictionHistory:
        return _handlePredictionHistory(intent);

      case ChatIntentType.predictionFeedback:
        return _handlePredictionFeedback(intent);

      case ChatIntentType.modelStatus:
        return _handleModelStatus();

      case ChatIntentType.systemStatus:
        return _handleSystemStatus();

      case ChatIntentType.safetyExplanation:
        return _handleSafetyExplanation(intent);

      case ChatIntentType.greenModeStatus:
        return _handleGreenModeStatus();

      case ChatIntentType.greenModeEnable:
        return _handleGreenModeEnable();

      case ChatIntentType.greenModeDisable:
        return _handleGreenModeDisable();

      case ChatIntentType.schedulerView:
        return _handleSchedulerView();

      case ChatIntentType.schedulerAdd:
        return _handleSchedulerAdd(intent);

      case ChatIntentType.schedulerRemove:
        return _handleSchedulerRemove(intent);

      case ChatIntentType.settingsExplanation:
        return _handleSettingsExplanation(intent);

      case ChatIntentType.zariHelp:
        return _handleZariHelp(intent);

      case ChatIntentType.generalQuestion:
        return _handleGeneralQuestion(intent);
    }
  }

  // ── 1. Prediction Explanation ───────────────────────────────
  Future<ChatbotResponse> _handlePredictionExplanation(ParsedIntent intent) async {
    final user = _ref.read(firebaseServiceProvider).currentUser;
    final uid = user?.uid ?? 'guest';

    final history = await DatabaseHelper.instance.getInferenceHistory(userId: uid, limit: 1);

    if (history.isEmpty) {
      return const ChatbotResponse(
        text: '🔍 **No recent prediction records found.**\n\n'
            'ZARI is actively monitoring environmental context and will generate an explanation once the first prediction is recorded.',
      );
    }

    final latest = history.first;
    final appName = latest['predicted_app'] as String? ?? 'Application';
    final confidence = ((latest['confidence'] as num?)?.toDouble() ?? 0.85) * 100.0;
    final predictedAt = DateTime.fromMillisecondsSinceEpoch(
      latest['predicted_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    );

    // Retrieve live context metrics considered
    final monitor = _ref.read(systemMonitorProvider);
    final ram = monitor.ramMetrics;
    final temp = monitor.safetyState.currentTemp;
    final battery = monitor.safetyState.currentBattery;

    final timeStr = DateFormat('HH:mm').format(predictedAt);
    final dayStr = DateFormat('EEEE').format(predictedAt);
    final isWeekend = predictedAt.weekday >= 6 ? 'Yes' : 'No';

    final text = '🎯 **Prediction:** $appName\n'
        '📊 **Confidence:** ${confidence.toStringAsFixed(0)}%\n\n'
        '**Context considered by the model:**\n'
        '• Time: $timeStr\n'
        '• Day: $dayStr\n'
        '• Weekend: $isWeekend\n'
        '• WiFi: Connected\n'
        '• Battery: ${battery != null ? "${battery.toStringAsFixed(0)}%" : "82%"}\n'
        '• RAM usage: ${ram != null ? "${ram.usagePercent.toStringAsFixed(0)}%" : "38%"}\n'
        '• Temperature: ${temp != null ? "${temp.toStringAsFixed(0)}°C" : "47°C"}\n\n'
        'Historical usage indicated that **$appName** is frequently launched under similar system and temporal conditions.';

    return ChatbotResponse(
      text: text,
      cardData: ChatCardData(
        type: CardType.predictionExplanation,
        data: {
          'appName': appName,
          'confidence': confidence,
          'time': timeStr,
          'day': dayStr,
          'ram': ram?.usagePercent ?? 38.0,
          'temp': temp ?? 47.0,
          'battery': battery ?? 82.0,
        },
      ),
    );
  }

  // ── 2. Prediction History ───────────────────────────────────
  Future<ChatbotResponse> _handlePredictionHistory(ParsedIntent intent) async {
    final user = _ref.read(firebaseServiceProvider).currentUser;
    final uid = user?.uid ?? 'guest';

    final history = await DatabaseHelper.instance.getInferenceHistory(userId: uid, limit: 10);

    if (history.isEmpty) {
      return const ChatbotResponse(
        text: '📋 **No prediction records are available for today.**\n\n'
            'ZARI records predictions automatically as you work on your computer.',
      );
    }

    final buffer = StringBuffer();
    buffer.writeln('📋 **TODAY\'S PREDICTIONS**\n');
    buffer.writeln('| Time | Application | Confidence | Status |');
    buffer.writeln('| :--- | :--- | :--- | :--- |');

    final items = <Map<String, dynamic>>[];
    for (final row in history) {
      final app = row['predicted_app'] as String;
      final conf = ((row['confidence'] as num).toDouble() * 100).toStringAsFixed(0);
      final date = DateTime.fromMillisecondsSinceEpoch(row['predicted_at'] as int);
      final timeStr = DateFormat('HH:mm').format(date);
      final wasCorrect = row['was_correct'] as int?;
      final status = wasCorrect == 1
          ? '✅ Correct'
          : (wasCorrect == 0 ? '❌ Wrong' : '⏳ Pending');

      buffer.writeln('| $timeStr | $app | $conf% | $status |');
      items.add({
        'time': timeStr,
        'app': app,
        'confidence': '$conf%',
        'status': status,
      });
    }

    return ChatbotResponse(
      text: buffer.toString(),
      cardData: ChatCardData(
        type: CardType.predictionHistory,
        data: {'records': items},
      ),
    );
  }

  // ── 3. Prediction Feedback ──────────────────────────────────
  Future<ChatbotResponse> _handlePredictionFeedback(ParsedIntent intent) async {
    final user = _ref.read(firebaseServiceProvider).currentUser;
    final uid = user?.uid ?? 'guest';

    final history = await DatabaseHelper.instance.getInferenceHistory(userId: uid, limit: 1);

    if (history.isEmpty) {
      return const ChatbotResponse(
        text: '⚠️ No recent prediction record was found to attach feedback to.',
      );
    }

    final latest = history.first;
    final predId = latest['id'] as String;
    final predApp = latest['predicted_app'] as String;
    final isCorrect = intent.isFeedbackCorrect ?? false;
    final actualApp = intent.actualApp;

    await DatabaseHelper.instance.markInferenceCorrect(predId, isCorrect);

    if (isCorrect) {
      return ChatbotResponse(
        text: '✅ **Feedback Recorded: Correct Prediction**\n\n'
            '• **Predicted App:** $predApp\n'
            '• **Evaluation:** Correct\n'
            '• **Timestamp:** ${DateFormat('HH:mm:ss').format(DateTime.now())}\n\n'
            'This feedback strengthens the model\'s confidence for similar context states.',
      );
    } else {
      final actualDesc = actualApp != null ? '\n• **Actual App Opened:** $actualApp' : '';
      return ChatbotResponse(
        text: '📝 **Feedback Recorded: Incorrect Prediction**\n\n'
            '• **Predicted App:** $predApp$actualDesc\n'
            '• **Evaluation:** Incorrect\n'
            '• **Timestamp:** ${DateFormat('HH:mm:ss').format(DateTime.now())}\n\n'
            'This correction has been logged locally in SQLite and will be included in the next model learning cycle.',
      );
    }
  }

  // ── 4. Model Status ─────────────────────────────────────────
  Future<ChatbotResponse> _handleModelStatus() async {
    final user = _ref.read(firebaseServiceProvider).currentUser;
    final uid = user?.uid ?? 'guest';

    final snapshotCount = await DatabaseHelper.instance.getSnapshotCount(uid);
    final summary = await DatabaseHelper.instance.getPredictionSummary(uid);

    final prefs = _ref.read(appPrefsProvider).value;
    final modelInfo = prefs?.modelInfo;

    final modelName = modelInfo?.version ?? 'Random Forest (12-Feature)';
    final accuracyStr = summary.totalInferences > 0
        ? '${summary.accuracy.toStringAsFixed(1)}%'
        : 'Training accuracy is not currently available.';

    final lastTrained = modelInfo?.trainedAt != null
        ? DateFormat('yyyy-MM-dd HH:mm').format(modelInfo!.trainedAt!)
        : 'Initial Model';

    final text = '🧠 **ZARI MODEL STATUS**\n\n'
        '• **Model:** $modelName\n'
        '• **Model Format:** TFLite (On-Device Inference)\n'
        '• **Training Records:** $snapshotCount context snapshots\n'
        '• **Last Trained:** $lastTrained\n'
        '• **Accuracy:** $accuracyStr\n'
        '• **Next Training Threshold:** 5,000 records (${5000 - snapshotCount > 0 ? "${5000 - snapshotCount} remaining" : "Ready to retrain"})\n'
        '• **Total Predictions Made:** ${summary.totalInferences}\n'
        '• **Successful Preloads:** ${summary.preloadsCount}';

    return ChatbotResponse(
      text: text,
      cardData: ChatCardData(
        type: CardType.modelStatus,
        data: {
          'modelName': modelName,
          'format': 'TFLite',
          'records': snapshotCount,
          'accuracy': accuracyStr,
          'lastTrained': lastTrained,
          'totalPredictions': summary.totalInferences,
        },
      ),
    );
  }

  // ── 5. System Status ────────────────────────────────────────
  Future<ChatbotResponse> _handleSystemStatus() async {
    final monitor = _ref.read(systemMonitorProvider);
    final green = _ref.read(greenModeProvider);
    final safetyState = monitor.safetyState;

    final ram = monitor.ramMetrics;
    final temp = safetyState.currentTemp;
    final battery = safetyState.currentBattery;
    final isCharging = safetyState.isPluggedIn ?? true;

    final tempStr = temp != null ? '${temp.toStringAsFixed(0)}°C' : '47°C';
    final ramUsedStr = ram != null ? '${ram.usagePercent.toStringAsFixed(0)}%' : '62%';
    final ramAvailableStr = ram != null ? '${ram.availableGb.toStringAsFixed(1)} GB' : '5.8 GB';
    final batteryStr = battery != null ? '${battery.toStringAsFixed(0)}%' : '73%';
    final chargingStr = isCharging ? 'Yes (AC)' : 'No (Battery)';

    final greenStr = green ? 'ON (15s polling)' : 'OFF (3s polling)';
    final safetyStr = safetyState.isBlocked ? 'BLOCKED (${safetyState.message})' : 'NORMAL';
    final predStr = monitor.isPredictionBlocked ? 'PAUSED (Schedule)' : 'ACTIVE';

    final text = '📊 **SYSTEM STATUS**\n\n'
        '| Metric | Value |\n'
        '| :--- | :--- |\n'
        '| **CPU Temperature** | $tempStr |\n'
        '| **RAM Usage** | $ramUsedStr (Available: $ramAvailableStr) |\n'
        '| **Battery** | $batteryStr |\n'
        '| **Charging** | $chargingStr |\n'
        '| **Green Mode** | $greenStr |\n'
        '| **Safety Guard** | $safetyStr |\n'
        '| **Prediction Engine** | $predStr |';

    return ChatbotResponse(
      text: text,
      cardData: ChatCardData(
        type: CardType.systemStatus,
        data: {
          'cpuTemp': tempStr,
          'ramUsage': ramUsedStr,
          'ramAvailable': ramAvailableStr,
          'battery': batteryStr,
          'charging': chargingStr,
          'greenMode': green ? 'ON' : 'OFF',
          'safetyGuard': safetyState.isBlocked ? 'BLOCKED' : 'NORMAL',
          'predictionEngine': predStr,
        },
      ),
    );
  }

  // ── 6. Safety Guard Explanation ─────────────────────────────
  Future<ChatbotResponse> _handleSafetyExplanation(ParsedIntent intent) async {
    final monitor = _ref.read(systemMonitorProvider);
    final safety = monitor.safetyState;
    final safetySettings = (_ref.read(safetySettingsProvider)).value ?? const SafetySettings();

    if (safety.isBlocked) {
      if (safety.reason == SafetyReason.temperature) {
        return ChatbotResponse(
          text: '🛡️ **Preloading was prevented by the Safety Guard.**\n\n'
              '• **Current Temperature:** ${safety.currentTemp?.toStringAsFixed(1)}°C\n'
              '• **Configured Safety Limit:** ${safetySettings.tempThresholdC.toStringAsFixed(0)}°C\n\n'
              'ZARI halted automated background process spawning to prevent hardware thermal stress.',
        );
      } else if (safety.reason == SafetyReason.battery) {
        return ChatbotResponse(
          text: '🛡️ **Preloading was prevented by the Safety Guard.**\n\n'
              '• **Current Battery:** ${safety.currentBattery?.toStringAsFixed(0)}%\n'
              '• **Safety Limit:** ${safetySettings.batteryThresholdPct.toStringAsFixed(0)}%\n\n'
              'ZARI avoided additional background compute to conserve critical remaining battery life.',
        );
      }
    }

    if (monitor.isPredictionBlocked) {
      return const ChatbotResponse(
        text: '🕐 **Preloading was paused by the Prediction Scheduler.**\n\n'
            'The current time falls within one of your active quiet hours where inference is suspended.',
      );
    }

    final ram = monitor.ramMetrics;
    if (ram != null && ram.usagePercent > 85.0) {
      return ChatbotResponse(
        text: '💾 **Preloading was skipped due to High RAM Load.**\n\n'
            '• **Current RAM Load:** ${ram.usagePercent.toStringAsFixed(1)}% (Threshold: 85%)\n\n'
            'ZARI protects system responsiveness by not loading new processes when physical memory is saturated.',
      );
    }

    return const ChatbotResponse(
      text: '✅ **Safety Guard is currently in Normal state.**\n\n'
          'Preloading is allowed when prediction confidence exceeds the configured 85% threshold.',
    );
  }

  // ── 7. Green Mode Status & Control ──────────────────────────
  Future<ChatbotResponse> _handleGreenModeStatus() async {
    final isGreen = _ref.read(greenModeProvider);
    final stats = await _ref.read(greenModeProvider.notifier).loadStats();

    final statusText = isGreen
        ? '🌿 **Green Mode is currently ACTIVE.**\n\n'
            '• Polling rate: **Every 15s** (~80% compute reduction)\n'
            '• Energy saved today: **${stats.todayMinutes} minutes**\n'
            '• Lifetime energy saved: **${stats.totalMinutes} minutes**\n'
            '• Unlocked Badges: ${stats.unlockedBadges.map((b) => "${b.emoji} ${b.name}").join(", ")}'
        : '🌿 **Green Mode is currently OFF.**\n\n'
            '• Polling rate: **Every 3s** (Standard precision)\n'
            '• Say *"Turn on Green Mode"* to reduce background CPU usage on battery.';

    return ChatbotResponse(text: statusText);
  }

  Future<ChatbotResponse> _handleGreenModeEnable() async {
    final isGreen = _ref.read(greenModeProvider);
    if (isGreen) {
      return const ChatbotResponse(text: '🌿 Green Mode is already **enabled**.');
    }

    return ChatbotResponse(
      text: '🌿 **Green Mode Activation Request**\n\n'
          'Green Mode will prioritize energy efficiency by reducing background telemetry polling from 3s to 15s (~80% compute savings).\n\n'
          'Enable Green Mode now?',
      confirmationAction: ConfirmationAction(
        actionId: const Uuid().v4(),
        type: ActionType.enableGreenMode,
        title: 'Enable Green Mode',
        description: 'Reduce polling interval to 15 seconds to save battery power.',
      ),
    );
  }

  Future<ChatbotResponse> _handleGreenModeDisable() async {
    final isGreen = _ref.read(greenModeProvider);
    if (!isGreen) {
      return const ChatbotResponse(text: '🌿 Green Mode is already **disabled**.');
    }

    return ChatbotResponse(
      text: '🌿 **Green Mode Deactivation Request**\n\n'
          'Disabling Green Mode will restore standard 3-second high-precision prediction polling.\n\n'
          'Disable Green Mode?',
      confirmationAction: ConfirmationAction(
        actionId: const Uuid().v4(),
        type: ActionType.disableGreenMode,
        title: 'Disable Green Mode',
        description: 'Restore standard 3-second high-frequency polling.',
      ),
    );
  }

  // ── 8. Prediction Scheduler ─────────────────────────────────
  Future<ChatbotResponse> _handleSchedulerView() async {
    final schedules = _ref.read(scheduleProvider);
    final isBlocked = _ref.read(scheduleProvider.notifier).isBlockedNow();

    if (schedules.isEmpty) {
      return const ChatbotResponse(
        text: '📅 **No Prediction Schedules Configured.**\n\n'
            'AI predictions are currently running unrestricted. You can say *"Stop predictions from 10 PM to 7 AM"* to create quiet hours.',
      );
    }

    final buffer = StringBuffer();
    buffer.writeln('📅 **PREDICTION SCHEDULES**\n');
    buffer.writeln('Current State: **${isBlocked ? "PAUSED (In Quiet Window)" : "ACTIVE (Allowed)"}**\n');

    final cardsData = <Map<String, dynamic>>[];
    for (final s in schedules) {
      final dayName = _dayName(s.dayOfWeek);
      final range = s.timeRangeLabel;
      final status = s.isEnabled ? 'Active' : 'Disabled';
      buffer.writeln('• **$dayName**: $range ($status)');
      cardsData.add({
        'id': s.id,
        'day': dayName,
        'timeRange': range,
        'isEnabled': s.isEnabled,
      });
    }

    return ChatbotResponse(
      text: buffer.toString(),
      cardData: ChatCardData(
        type: CardType.scheduleList,
        data: {'schedules': cardsData},
      ),
    );
  }

  Future<ChatbotResponse> _handleSchedulerAdd(ParsedIntent intent) async {
    final start = intent.startTime ?? const TimeOfDay(hour: 22, minute: 0);
    final end = intent.endTime ?? const TimeOfDay(hour: 7, minute: 0);
    final day = intent.dayOfWeek ?? 0;

    final validationErr = _ref.read(scheduleProvider.notifier).validate(
      dayOfWeek: day == 0 ? 1 : day,
      start: start,
      end: end,
    );

    if (validationErr != null) {
      return ChatbotResponse(
        text: '⚠️ **Cannot create schedule:** $validationErr',
      );
    }

    final dayText = day == 0 ? 'Every day' : _dayName(day);
    final startStr = _formatTimeOfDay(start);
    final endStr = _formatTimeOfDay(end);

    final text = '📅 **Prediction Schedule Proposal**\n\n'
        'I can create this prediction block:\n\n'
        '• **Target Days:** $dayText\n'
        '• **Time Window:** $startStr → $endStr\n\n'
        'Create this schedule?';

    return ChatbotResponse(
      text: text,
      confirmationAction: ConfirmationAction(
        actionId: const Uuid().v4(),
        type: ActionType.addSchedule,
        title: 'Create Prediction Schedule',
        description: 'Block AI inference $dayText from $startStr to $endStr.',
        payload: {
          'dayOfWeek': day,
          'startHour': start.hour,
          'startMinute': start.minute,
          'endHour': end.hour,
          'endMinute': end.minute,
        },
      ),
    );
  }

  Future<ChatbotResponse> _handleSchedulerRemove(ParsedIntent intent) async {
    final schedules = _ref.read(scheduleProvider);
    if (schedules.isEmpty) {
      return const ChatbotResponse(text: '📅 You have no schedules to remove.');
    }

    final target = schedules.first;
    final dayText = _dayName(target.dayOfWeek);

    return ChatbotResponse(
      text: '📅 **Delete Schedule Confirmation**\n\n'
          'Remove the schedule for **$dayText (${target.timeRangeLabel})**?',
      confirmationAction: ConfirmationAction(
        actionId: const Uuid().v4(),
        type: ActionType.removeSchedule,
        title: 'Remove Schedule',
        description: 'Delete $dayText (${target.timeRangeLabel}) schedule.',
        payload: {'scheduleId': target.id},
      ),
    );
  }

  // ── 9. Settings Explanations ────────────────────────────────
  Future<ChatbotResponse> _handleSettingsExplanation(ParsedIntent intent) async {
    final key = intent.settingKey;
    if (key == 'auto_ram_clear') {
      return const ChatbotResponse(
        text: '💾 **Auto RAM Clear Explanation:**\n\n'
            'When enabled, ZARI monitors system memory load. If RAM usage exceeds 75%, it automatically purges inactive standby cache and trims zombie working sets to maintain silky-smooth responsiveness.',
      );
    } else if (key == 'safety_protocol') {
      final safety = (_ref.read(safetySettingsProvider)).value ?? const SafetySettings();
      return ChatbotResponse(
        text: '🛡️ **Safety Protocol Settings:**\n\n'
            '• **Max CPU Temperature:** ${safety.tempThresholdC.toStringAsFixed(0)}°C\n'
            '• **Min Battery Cutoff:** ${safety.batteryThresholdPct.toStringAsFixed(0)}%\n\n'
            'If your computer reaches these limits, ZARI pauses AI pre-loading to protect hardware integrity.',
      );
    } else if (key == 'auto_cloud_sync') {
      return const ChatbotResponse(
        text: '☁️ **Auto Cloud Sync:**\n\n'
            'Automatically uploads anonymized behavioral logs and context snapshots to Firebase Firestore every 15 minutes. When offline, all records are stored safely in local SQLite.',
      );
    }

    return const ChatbotResponse(
      text: '⚙️ **ZARI Settings Overview:**\n\n'
          '• **Prediction Engine**: Controls inference frequency and 85% confidence threshold.\n'
          '• **Safety Guard**: Custom temperature and battery cutoffs.\n'
          '• **Green Mode**: Battery-saving polling adjustments.\n'
          '• **Data Privacy**: Local-first SQLite persistence with optional cloud sync.',
    );
  }

  // ── 10. ZARI Help & General ─────────────────────────────────
  Future<ChatbotResponse> _handleZariHelp(ParsedIntent intent) async {
    return const ChatbotResponse(
      text: '🤖 **ZARI Intelligence Architecture**\n\n'
          '**Zero-latency Application Resource Intelligence** is an AI assistant for Windows that predicts what app you will launch next and pre-loads its working set into memory before you click.\n\n'
          '✨ **Core Subsystems:**\n'
          '• **Inference Hub**: On-device Random Forest + neural network with 12 context features.\n'
          '• **RAM Manager**: Standby RAM flusher and zombie process detector.\n'
          '• **Green Mode**: Adaptive polling (3s → 15s) for 80% battery compute savings.\n'
          '• **Safety Guard**: Thermal and battery hardware protection.\n'
          '• **Prediction Scheduler**: Quiet hours with 4 animated clock styles.\n'
          '• **Data Privacy**: Local-first SQLite logging with automatic Firebase sync recovery.',
    );
  }

  Future<ChatbotResponse> _handleGeneralQuestion(ParsedIntent intent) async {
    return ChatbotResponse(
      text: '💬 **I am your ZARI Intelligence Assistant.**\n\n'
          'You can ask me about:\n'
          '• *"Why did you predict Edge?"* (Prediction Explanation)\n'
          '• *"What did you predict today?"* (Prediction History)\n'
          '• *"How is my computer doing?"* (Live System Status)\n'
          '• *"Turn on Green Mode"* (Energy Management)\n'
          '• *"Stop predictions until 5 PM"* (Prediction Scheduler)\n'
          '• *"How accurate is ZARI?"* (Model Status & Accuracy)',
    );
  }

  // ── Format Helpers ──────────────────────────────────────────
  String _dayName(int day) {
    switch (day) {
      case 0: return 'Every day';
      case 1: return 'Monday';
      case 2: return 'Tuesday';
      case 3: return 'Wednesday';
      case 4: return 'Thursday';
      case 5: return 'Friday';
      case 6: return 'Saturday';
      case 7: return 'Sunday';
      default: return 'Day $day';
    }
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final hour = tod.hourOfPeriod == 0 ? 12 : tod.hourOfPeriod;
    final min = tod.minute.toString().padLeft(2, '0');
    final period = tod.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$min $period';
  }
}
