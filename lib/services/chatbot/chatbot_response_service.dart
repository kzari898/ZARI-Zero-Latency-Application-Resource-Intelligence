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
import '../action_engine_service.dart';
import '../engine_status_service.dart';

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
        return _handleModelStatus(intent.lang);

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

      case ChatIntentType.nextApp:
        return _handleNextApp(intent.lang);
      case ChatIntentType.preloadStatus:
        return _handlePreloadStatus(intent.lang);
      case ChatIntentType.preloadRule:
        return _handlePreloadRule(intent.lang);
      case ChatIntentType.notifications:
        return _handleNotifications(intent.lang);
      case ChatIntentType.zombies:
        return _handleZombies(intent.lang);
      case ChatIntentType.openApp:
        return _handleOpenApp(intent);
      case ChatIntentType.greeting:
        return ChatbotResponse(text: _t(intent.lang,
            'Hi! Ask me what you will open next, what is preloaded, how accurate ZARI is, or how your PC is doing.',
            'Assalam o alaikum! Mujh se poochiye: agla app kaun sa hoga, kya preload hai, ZARI kitna sahi hai, ya PC kaisa chal raha hai.',
            'السلام علیکم! مجھ سے پوچھیں: اگلی ایپ کون سی ہو گی، کیا پری لوڈ ہے، زاری کتنا درست ہے، یا کمپیوٹر کیسا چل رہا ہے۔'));
      case ChatIntentType.thanks:
        return ChatbotResponse(text: _t(intent.lang, 'You are welcome!', 'Koi baat nahi! Aur kuch poochna ho to batayein.',
            'کوئی بات نہیں! مزید کچھ پوچھنا ہو تو بتائیں۔'));
      case ChatIntentType.help:
        return _handleGeneralQuestion(intent, understood: true);
      case ChatIntentType.generalQuestion:
        return _handleGeneralQuestion(intent);
    }
  }

  /// Latest engine status: the copy the app already polls every 3 s, else one file read.
  Future<EngineStatus?> _engine() async =>
      _ref.read(engineStatusProvider).value ?? await EngineStatusService.read();

  static String _pct(double? v) => v == null ? '--' : '${v.toStringAsFixed(0)}%';

  // ── 1. Prediction Explanation ───────────────────────────────
  // The engine's live prediction (what the dashboard shows); the Inference screen's
  // last saved run only when the engine is not running. Unknown values show "--".
  Future<ChatbotResponse> _handlePredictionExplanation(ParsedIntent intent) async {
    final st = await _engine();
    final monitor = _ref.read(systemMonitorProvider);
    final ram = monitor.ramMetrics?.usagePercent;
    final temp = st?.cpuTempC ?? monitor.safetyState.currentTemp;
    final battery = st?.batteryPct ?? monitor.safetyState.currentBattery;

    String appName;
    double confidence;
    DateTime at;
    var extra = '';
    if (st != null && st.isLive && st.predictedApp != null) {
      appName = st.predictedApp!;
      confidence = (st.confidence ?? 0) * 100;
      at = st.updatedAt;
      final others = st.top.skip(1).take(2).map((t) => '${t.$1} ${(t.$2 * 100).toStringAsFixed(0)}%').join(', ');
      extra = '🧠 **Model:** ${st.model ?? st.primaryModel}'
          '${st.verifierApp == null ? '' : st.verifierAgreed ? ' (second model agrees)' : ' (second model says ${st.verifierApp})'}\n'
          '${others.isEmpty ? '' : '🔁 **Also likely:** $others\n'}';
    } else {
      final uid = _ref.read(firebaseServiceProvider).currentUser?.uid ?? 'guest';
      final history = await DatabaseHelper.instance.getInferenceHistory(userId: uid, limit: 1);
      if (history.isEmpty) {
        return const ChatbotResponse(
          text: '🔍 **No prediction yet.** The background engine is not running and no prediction has been saved.',
        );
      }
      final latest = history.first;
      appName = latest['predicted_app'] as String? ?? 'Application';
      confidence = ((latest['confidence'] as num?)?.toDouble() ?? 0) * 100;
      at = DateTime.fromMillisecondsSinceEpoch(latest['predicted_at'] as int? ?? 0);
      extra = '⚠️ The background engine is not running: this is the last saved prediction.\n';
    }

    final timeStr = DateFormat('HH:mm').format(at);
    final dayStr = DateFormat('EEEE').format(at);
    final text = '🎯 **Prediction:** $appName\n'
        '📊 **Confidence:** ${confidence.toStringAsFixed(0)}%\n'
        '$extra\n'
        '**Context the model looked at:**\n'
        '• Time: $timeStr, $dayStr${at.weekday >= 6 ? ' (weekend)' : ''}\n'
        '${st?.activeApp == null ? '' : '• App in use: ${st!.activeApp}\n'}'
        '• Battery: ${_pct(battery)}\n'
        '• RAM usage: ${_pct(ram)}\n'
        '• CPU temperature: ${temp == null ? '--' : '${temp.toStringAsFixed(0)}°C'}\n\n'
        'In your own history, **$appName** was usually the app you opened in a context like this.';

    return ChatbotResponse(
      text: text,
      cardData: ChatCardData(
        type: CardType.predictionExplanation,
        data: {'appName': appName, 'confidence': confidence, 'time': timeStr, 'day': dayStr},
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
    buffer.writeln('📋 **RECENT PREDICTIONS**\n');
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
  // Two different numbers, named apart: the test score from training (what
  // Settings shows) and the engine's live 7-day hit rate.
  Future<ChatbotResponse> _handleModelStatus(ChatLang lang) async {
    final user = _ref.read(firebaseServiceProvider).currentUser;
    final snapshotCount = await DatabaseHelper.instance.getSnapshotCount(user?.uid ?? 'guest');
    final prefs = _ref.read(appPrefsProvider).value;
    final info = prefs?.modelInfo;
    final slots = (prefs?.maxPreloadApps ?? 5).clamp(1, 5);
    final engine = await _engine();

    final testAcc = info?.preloadAccuracyLabel(slots) ?? '--';
    final firstGuess = info?.accuracy != null ? '${(info!.accuracy! * 100).toStringAsFixed(1)}%' : '--';
    final live = engine?.hitRate != null
        ? '${(engine!.hitRate! * 100).toStringAsFixed(1)}% (${engine.hits} of ${engine.hits + engine.misses} launches)'
        : _t(lang, 'not measured yet', 'abhi measure nahi hua', 'ابھی ناپا نہیں گیا');
    final trained = info?.trainedAt != null ? DateFormat('yyyy-MM-dd HH:mm').format(info!.trainedAt!) : '--';
    final model = engine?.primaryModel ?? info?.version ?? 'Random Forest';

    final text = '${_t(lang, '🧠 **Model accuracy**', '🧠 **Model ki accuracy**', '🧠 **ماڈل کی درستگی**')}\n\n'
        '• ${_t(lang, 'Test accuracy with your $slots preloaded apps', 'Test accuracy (aap ke $slots preload apps ke saath)', 'ٹیسٹ درستگی ($slots پری لوڈ ایپس کے ساتھ)')}: **$testAcc**\n'
        '• ${_t(lang, 'First guess alone', 'Sirf pehla guess', 'صرف پہلا اندازہ')}: **$firstGuess**\n'
        '• ${_t(lang, 'Live hit rate, last 7 days', 'Live hit rate, pichle 7 din', 'لائیو ہٹ ریٹ، پچھلے 7 دن')}: **$live**\n'
        '• ${_t(lang, 'Model', 'Model', 'ماڈل')}: $model · ${_t(lang, 'trained', 'train hua', 'ٹرین ہوا')} $trained · $snapshotCount ${_t(lang, 'snapshots', 'snapshots', 'اسنیپ شاٹس')}\n\n'
        '${_t(lang,
            'The test accuracy is what Settings shows: how often the app you opened was among your $slots preloaded apps, checked on data the model never saw. The live hit rate counts real launches that were already warm.',
            'Test accuracy wahi hai jo Settings mein hai: jo app aap ne khola, kitni baar woh aap ke $slots preload apps mein tha (naye data par check kiya). Live hit rate asal launches ginta hai jo pehle se tayyar the.',
            'ٹیسٹ درستگی وہی ہے جو سیٹنگز میں ہے: جو ایپ آپ نے کھولی، کتنی بار وہ آپ کی $slots پری لوڈ ایپس میں تھی۔ لائیو ہٹ ریٹ اصل لانچز گنتا ہے جو پہلے سے تیار تھے۔')}';

    return ChatbotResponse(
      text: text,
      cardData: ChatCardData(
        type: CardType.modelStatus,
        data: {
          'modelName': model,
          'format': 'Random Forest + TFLite',
          'records': snapshotCount,
          'accuracy': testAcc,
          'lastTrained': trained,
          'totalPredictions': engine == null ? 0 : engine.hits + engine.misses,
        },
      ),
    );
  }

  // ── 5. System Status ────────────────────────────────────────
  Future<ChatbotResponse> _handleSystemStatus() async {
    final monitor = _ref.read(systemMonitorProvider);
    final green = _ref.read(greenModeProvider);
    final safetyState = monitor.safetyState;

    final st = await _engine();
    final ram = monitor.ramMetrics;
    final temp = st?.cpuTempC ?? safetyState.currentTemp;
    final battery = st?.batteryPct ?? safetyState.currentBattery;
    final isCharging = safetyState.isPluggedIn;

    final tempStr = temp != null ? '${temp.toStringAsFixed(0)}°C' : '--';
    final ramUsedStr = _pct(ram?.usagePercent);
    final ramAvailableStr = ram != null ? '${ram.availableGb.toStringAsFixed(1)} GB' : '--';
    final batteryStr = _pct(battery);
    final chargingStr = isCharging == null ? '--' : isCharging ? 'Yes (AC)' : 'No (Battery)';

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

    if (safety.reason == SafetyReason.ram) {
      return ChatbotResponse(
        text: '💾 **Predictions are paused: RAM is too full.**\n\n'
            '• **RAM in use:** ${safety.currentRam?.toStringAsFixed(0)}%\n'
            '• **RAM limit:** ${safety.ramThreshold.toStringAsFixed(0)}% (Safety screen)\n\n'
            'ZARI stops predicting and preloading so it does not add to the memory pressure. It resumes on its own '
            'once RAM drops under the limit.',
      );
    }

    return const ChatbotResponse(
      text: '✅ **Safety Guard is currently in Normal state.**\n\n'
          'Preloading runs normally: ZARI warms your top apps (up to your preload count) that are at least 10% likely.',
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
    if (key == 'safety_protocol') {
      final safety = (_ref.read(safetySettingsProvider)).value ?? const SafetySettings();
      return ChatbotResponse(
        text: '🛡️ **Safety Protocol Settings:**\n\n'
            '• **Max CPU Temperature:** ${safety.tempThresholdC.toStringAsFixed(0)}°C\n'
            '• **Min Battery Cutoff:** ${safety.batteryThresholdPct.toStringAsFixed(0)}%\n'
            '• **Max RAM in use:** ${safety.ramThresholdPct.toStringAsFixed(0)}% (predictions stop at or over it)\n\n'
            'If your computer reaches the temperature or battery limit, ZARI pauses pre-loading; at the RAM limit it '
            'also stops predicting.',
      );
    } else if (key == 'auto_cloud_sync') {
      final on = _ref.read(appPrefsProvider).value?.autoCloudSync ?? true;
      return ChatbotResponse(
        text: '☁️ **Auto Cloud Sync is ${on ? 'on' : 'off'}.**\n\n'
            'Logs and context snapshots are always saved on this PC first (SQLite). With Auto Cloud Sync on, the ones not yet '
            'uploaded go to your Firebase account when ZARI starts and whenever the internet comes back. '
            'When you are offline, the offline notice also has a Retry Sync button.',
      );
    }

    return const ChatbotResponse(
      text: '⚙️ **ZARI Settings Overview:**\n\n'
          '• **Prediction Engine**: Preloads your top apps (up to your count) that are at least 10% likely.\n'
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
          '• **Inference Hub**: On-device Random Forest + neural network with 14 context features.\n'
          '• **RAM Manager**: Standby RAM flusher and zombie process detector.\n'
          '• **Green Mode**: Checks every 15 s instead of 3 s and pauses preloading, to save battery.\n'
          '• **Safety Guard**: Thermal and battery hardware protection.\n'
          '• **Prediction Scheduler**: Quiet hours when nothing is predicted or preloaded.\n'
          '• **Data Privacy**: Local-first SQLite logging with automatic Firebase sync recovery.',
    );
  }

  Future<ChatbotResponse> _handleGeneralQuestion(ParsedIntent intent, {bool understood = false}) async {
    final l = intent.lang;
    final lead = understood
        ? _t(l, '💬 **Here is what I can do:**', '💬 **Main yeh sab kar sakta hoon:**', '💬 **میں یہ سب کر سکتا ہوں:**')
        : _t(l, '💬 **I did not catch that.** I can help with:',
            '💬 **Yeh samajh nahi aaya.** Main in cheezon mein madad kar sakta hoon:',
            '💬 **یہ سمجھ نہیں آیا۔** میں ان چیزوں میں مدد کر سکتا ہوں:');
    final items = [
      ('Which app will I open next?', 'Agla app kaun sa hoga?', 'اگلی ایپ کون سی ہو گی؟'),
      ('What is preloaded right now?', 'Abhi kya preload hai?', 'ابھی کیا پری لوڈ ہے؟'),
      ('Why did you predict Edge?', 'Edge kyun predict kiya?', 'ایج کیوں پیش گوئی کی؟'),
      ('How accurate is ZARI?', 'ZARI kitna sahi hai?', 'زاری کتنا درست ہے؟'),
      ('How is my PC doing?', 'Mera PC kaisa chal raha hai?', 'میرا کمپیوٹر کیسا چل رہا ہے؟'),
      ('When do notifications come?', 'Notification kab aati hai?', 'اطلاع کب آتی ہے؟'),
      ('Open Spotify', 'Spotify kholo', 'اسپاٹیفائی کھولو'),
      ('Turn on green mode', 'Green mode on karo', 'گرین موڈ آن کرو'),
      ('Stop predictions from 10 PM to 7 AM', 'Raat 10 pm se 7 am tak prediction band karo', 'رات 10 pm سے 7 am تک پیش گوئی بند کرو'),
      ('Any zombie apps?', 'Koi app atka hua hai?', 'کوئی ایپ اٹکی ہوئی ہے؟'),
    ];
    return ChatbotResponse(
      text: '$lead\n\n${items.map((i) => '• *${_t(l, i.$1, i.$2, i.$3)}*').join('\n')}',
    );
  }

  // ── 11. Next app ────────────────────────────────────────────
  Future<ChatbotResponse> _handleNextApp(ChatLang l) async {
    final st = await _engine();
    if (st == null || !st.isLive || st.predictedApp == null) {
      return ChatbotResponse(text: _t(l,
          'The background engine is not running, so there is no live prediction right now.',
          'Background engine abhi nahi chal raha, is liye live prediction nahi hai.',
          'بیک گراؤنڈ انجن ابھی نہیں چل رہا، اس لیے لائیو پیش گوئی نہیں ہے۔'));
    }
    final others = st.top.skip(1).take(2).map((t) => '${t.$1} ${(t.$2 * 100).toStringAsFixed(0)}%').join(', ');
    final pct = ((st.confidence ?? 0) * 100).toStringAsFixed(0);
    return ChatbotResponse(text:
        '🎯 ${_t(l, 'Next app', 'Agla app', 'اگلی ایپ')}: **${st.predictedApp}** ($pct%)'
        '${others.isEmpty ? '' : '\n${_t(l, 'Also likely', 'Yeh bhi ho sakte hain', 'یہ بھی ممکن ہیں')}: $others'}'
        '\n\n${_t(l,
            'Open apps are never predicted. An app you closed in the last 30 minutes comes back only at 85% or more.',
            'Khuli apps predict nahi hotin. Jo app pichle 30 minute mein band hui, woh sirf 85% ya zyada par wapas aati hai.',
            'کھلی ایپس کی پیش گوئی نہیں ہوتی۔ جو ایپ پچھلے 30 منٹ میں بند ہوئی، وہ صرف 85% یا زیادہ پر واپس آتی ہے۔')}');
  }

  // ── 12. What is preloaded ───────────────────────────────────
  Future<ChatbotResponse> _handlePreloadStatus(ChatLang l) async {
    final st = await _engine();
    final slots = (_ref.read(appPrefsProvider).value?.maxPreloadApps ?? 5).clamp(1, 5);
    final floor = ((_ref.read(appPrefsProvider).value?.preloadFloor ?? 0.10) * 100).round();
    if (st == null || !st.isLive) {
      return ChatbotResponse(text: _t(l, 'The background engine is not running, so nothing is preloaded.',
          'Background engine nahi chal raha, is liye kuch preload nahi hai.', 'بیک گراؤنڈ انجن نہیں چل رہا، اس لیے کچھ پری لوڈ نہیں۔'));
    }
    if (st.preloads.isEmpty) {
      final why = st.blocked ?? _t(l, 'no app is likely enough ($floor% or more)', 'koi app $floor% se zyada likely nahi', 'کوئی ایپ $floor% سے زیادہ ممکن نہیں');
      return ChatbotResponse(text: '${_t(l, 'Nothing is preloaded right now', 'Abhi kuch preload nahi', 'ابھی کچھ پری لوڈ نہیں')}: $why.');
    }
    final rows = st.preloads.map((p) {
      final warm = p.state == 'warm' || p.state == 'warmed';
      return '• **${p.app}** ${(p.probability * 100).toStringAsFixed(0)}% · '
          '${warm ? _t(l, 'warm in RAM', 'RAM mein tayyar', 'ریم میں تیار') : p.state}${p.source == 'pinned' ? ' 📌' : ''}';
    }).join('\n');
    return ChatbotResponse(text: '⚡ ${_t(l, 'Preloaded', 'Preload', 'پری لوڈ')} (${st.preloads.length}/$slots):\n$rows');
  }

  // ── 13. The preload rule ────────────────────────────────────
  Future<ChatbotResponse> _handlePreloadRule(ChatLang l) async {
    final prefs = _ref.read(appPrefsProvider).value;
    final slots = (prefs?.maxPreloadApps ?? 5).clamp(1, 5);
    final heavy = ((prefs?.minConfidence ?? 0.85) * 100).round();
    final strict = prefs?.predictionMode == 'strict';
    final floor = ((prefs?.preloadFloor ?? 0.10) * 100).round();
    return ChatbotResponse(text: _t(l,
        '📐 **How ZARI picks apps to preload** (${strict ? 'Strict' : 'Smart'} mode)\n\n'
            '• Pinned apps first, then the model\'s top apps, up to your count ($slots).\n'
            '• An app needs at least **$floor%** likelihood (Settings → ${strict ? 'Confidence Bar' : 'Minimum Chance'}).\n'
            '• Open apps are skipped. An app you closed is warmed again at once only at **$heavy%** or more; otherwise after 30 minutes.\n'
            '• Heavy apps (games, Android Studio) are launched in the background only at **$heavy%** or more.\n'
            '• Everything pauses on high CPU temperature, low battery, green mode or quiet hours.',
        '📐 **ZARI preload ke liye apps kaise chunta hai**\n\n'
            '• Pehle pinned apps, phir model ke top apps, aap ki ginti ($slots) tak.\n'
            '• App kam az kam **$floor%** likely honi chahiye (${strict ? 'Strict' : 'Smart'} mode).\n'
            '• Khuli apps skip. Band ki hui app foran sirf **$heavy%** ya zyada par warm hoti hai, warna 30 minute baad.\n'
            '• Heavy apps (games, Android Studio) sirf **$heavy%** ya zyada par background mein chalti hain.\n'
            '• CPU garam ho, battery kam ho, green mode ya quiet hours hon to sab ruk jata hai.',
        '📐 **زاری پری لوڈ کے لیے ایپس کیسے چنتا ہے**\n\n'
            '• پہلے پن کی ہوئی ایپس، پھر ماڈل کی سب سے ممکن ایپس، آپ کی گنتی ($slots) تک۔\n'
            '• ایپ کم از کم **$floor%** ممکن ہونی چاہیے۔\n'
            '• کھلی ایپس چھوڑ دی جاتی ہیں۔ بند کی ہوئی ایپ فوراً صرف **$heavy%** یا زیادہ پر وارم ہوتی ہے، ورنہ 30 منٹ بعد۔\n'
            '• بھاری ایپس صرف **$heavy%** یا زیادہ پر پس منظر میں کھلتی ہیں۔\n'
            '• سی پی یو گرم ہو، بیٹری کم ہو، گرین موڈ یا خاموش اوقات ہوں تو سب رک جاتا ہے۔'));
  }

  // ── 14. Notifications ───────────────────────────────────────
  Future<ChatbotResponse> _handleNotifications(ChatLang l) async {
    final prefs = _ref.read(appPrefsProvider).value;
    final on = prefs?.predictionNotifications ?? true;
    final bar = ((prefs?.minConfidence ?? 0.85) * 100).round();
    final state = on
        ? _t(l, 'Notifications are **on**.', 'Notifications **on** hain.', 'اطلاعات **آن** ہیں۔')
        : _t(l, 'Notifications are **off** (Settings → Inference notifications).',
            'Notifications **off** hain (Settings → Inference notifications).', 'اطلاعات **بند** ہیں۔');
    return ChatbotResponse(text: '🔔 $state\n\n${_t(l,
        'ZARI shows at most one "ready" notification every 30 minutes. An app that is $bar% or more likely skips that wait and is announced at once. An app is not announced again until 30 minutes after its last notification or after you closed it. Games snooze them.',
        'ZARI har 30 minute mein zyada se zyada ek notification deta hai. Jo app $bar% ya zyada likely ho, woh intezar nahi karti aur foran batayi jati hai. Jo app aap ne band ki, uski notification 30 minute baad hi dobara aati hai. Game ke dauran notifications band rehti hain.',
        'زاری ہر 30 منٹ میں زیادہ سے زیادہ ایک اطلاع دیتا ہے۔ جو ایپ $bar% یا زیادہ ممکن ہو، وہ انتظار کیے بغیر فوراً بتائی جاتی ہے۔ جو ایپ آپ نے بند کی، اس کی اطلاع 30 منٹ بعد ہی دوبارہ آتی ہے۔')}');
  }

  // ── 15. Zombie apps ─────────────────────────────────────────
  Future<ChatbotResponse> _handleZombies(ChatLang l) async {
    final zombies = _ref.read(systemMonitorProvider).processes.where((p) => p.isZombie).toList();
    if (zombies.isEmpty) {
      return ChatbotResponse(text: _t(l, '✅ No zombie or frozen apps right now.', '✅ Abhi koi app atki hui nahi.', '✅ ابھی کوئی ایپ اٹکی ہوئی نہیں۔'));
    }
    final list = zombies.take(8).map((p) => '• ${p.displayName} · ${p.memoryMb.toStringAsFixed(0)} MB').join('\n');
    return ChatbotResponse(text: '🧟 ${_t(l, '${zombies.length} zombie app(s)', '${zombies.length} atki hui app(s)', '${zombies.length} اٹکی ہوئی ایپس')}:\n$list\n\n'
        '${_t(l, 'Open Zombie processes to end them.', 'Inhein band karne ke liye Zombie processes page kholein.', 'انہیں بند کرنے کے لیے زومبی صفحہ کھولیں۔')}');
  }

  // ── 16. Open an app ─────────────────────────────────────────
  Future<ChatbotResponse> _handleOpenApp(ParsedIntent intent) async {
    final app = intent.appName!;
    final ok = await _ref.read(actionEngineProvider.notifier).resumePreloadedApp(app);
    return ChatbotResponse(text: ok
        ? _t(intent.lang, '🚀 Opening **$app**.', '🚀 **$app** khul raha hai.', '🚀 **$app** کھل رہی ہے۔')
        : _t(intent.lang, 'I could not open **$app**. Is it installed?', '**$app** nahi khul saka. Kya yeh installed hai?',
            '**$app** نہیں کھل سکی۔ کیا یہ انسٹال ہے؟'));
  }

  /// The reply in the user's language.
  static String _t(ChatLang l, String en, String roman, String urdu) => switch (l) {
        ChatLang.english => en,
        ChatLang.roman => roman,
        ChatLang.urdu => urdu,
      };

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
