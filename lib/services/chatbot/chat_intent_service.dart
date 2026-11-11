// ============================================================
//  services/chatbot/chat_intent_service.dart
//  NLP Intent Classification & Entity Extraction for ZARI
//  Intelligence System Assistant.
// ============================================================

import 'package:flutter/material.dart';
import '../../models/chat_intent.dart';

class ChatIntentService {
  static ParsedIntent parse(String input) {
    final raw = input.trim();
    final q = raw.toLowerCase();

    // 1. Prediction Feedback
    final feedbackIntent = _parseFeedback(q, raw);
    if (feedbackIntent != null) return feedbackIntent;

    // 2. Green Mode Controls & Status
    if (_containsAny(q, ['turn on green', 'enable green', 'activate green', 'start green'])) {
      return ParsedIntent(type: ChatIntentType.greenModeEnable, rawText: raw);
    }
    if (_containsAny(q, ['turn off green', 'disable green', 'deactivate green', 'stop green'])) {
      return ParsedIntent(type: ChatIntentType.greenModeDisable, rawText: raw);
    }
    if (_containsAny(q, ['green mode', 'green status', 'is green', 'polling slower', 'battery saving'])) {
      return ParsedIntent(type: ChatIntentType.greenModeStatus, rawText: raw);
    }

    // 3. Scheduler Controls (Add / Remove / View)
    final schedAdd = _parseSchedulerAdd(q, raw);
    if (schedAdd != null) return schedAdd;

    if (_containsAny(q, ['remove schedule', 'delete schedule', 'cancel schedule', 'clear schedule'])) {
      return ParsedIntent(
        type: ChatIntentType.schedulerRemove,
        rawText: raw,
        scheduleId: _extractScheduleId(q),
      );
    }

    if (_containsAny(q, ['show schedule', 'view schedule', 'my schedule', 'prediction schedule', 'quiet hours', 'predictions allowed', 'are predictions blocked'])) {
      return ParsedIntent(type: ChatIntentType.schedulerView, rawText: raw);
    }

    // 4. Safety Guard & Preload Blocking Explanation
    if (_containsAny(q, ['why didn\'t you preload', 'why did not preload', 'why preloading blocked', 'why stopped preloading', 'why is prediction blocked', 'safety guard reason', 'why didn\'t preload', 'why not preload'])) {
      return ParsedIntent(
        type: ChatIntentType.safetyExplanation,
        rawText: raw,
        appName: _extractAppName(raw),
      );
    }

    // 5. Prediction Explanation
    if (_containsAny(q, ['why did you predict', 'why predict', 'explain prediction', 'how did you predict', 'why was predicted', 'reason for prediction', 'how was this predicted', 'prediction logic'])) {
      return ParsedIntent(
        type: ChatIntentType.predictionExplanation,
        rawText: raw,
        appName: _extractAppName(raw),
      );
    }

    // 6. Prediction History
    if (_containsAny(q, ['what did you predict', 'show my prediction', 'prediction history', 'predictions today', 'predictions yesterday', 'predicted today', 'how many prediction'])) {
      return ParsedIntent(type: ChatIntentType.predictionHistory, rawText: raw);
    }

    // 7. Model Status & Learning Metrics
    if (_containsAny(q, ['how accurate', 'model accuracy', 'when was the model trained', 'when will the model train', 'training records', 'dataset size', 'model status', 'learning status', 'training data count'])) {
      return ParsedIntent(type: ChatIntentType.modelStatus, rawText: raw);
    }

    // 8. System Status & Hardware Telemetry
    if (_containsAny(q, ['how is my system', 'how is my computer', 'system status', 'ram usage', 'cpu temp', 'cpu temperature', 'is my battery low', 'battery percentage', 'hardware health', 'my ram', 'temperature'])) {
      return ParsedIntent(type: ChatIntentType.systemStatus, rawText: raw);
    }

    // 9. Settings Explanations
    if (_containsAny(q, ['what does auto ram', 'auto ram clear', 'what is safety protocol', 'what does auto cloud sync', 'prediction threshold', 'data retention', 'what is green mode'])) {
      return ParsedIntent(
        type: ChatIntentType.settingsExplanation,
        rawText: raw,
        settingKey: _extractSettingKey(q),
      );
    }

    // 10. ZARI Help & General Architecture
    if (_containsAny(q, ['what is zari', 'how does zari learn', 'what data does zari collect', 'stored locally', 'synchronized to firebase', 'sync to cloud', 'what is zero latency', 'explain zari'])) {
      return ParsedIntent(type: ChatIntentType.zariHelp, rawText: raw);
    }

    // 11. Fallback / General Technical
    return ParsedIntent(type: ChatIntentType.generalQuestion, rawText: raw);
  }

  // ── Helper Extractors ───────────────────────────────────────

  static ParsedIntent? _parseFeedback(String q, String raw) {
    final isWrong = _containsAny(q, [
      'prediction was wrong',
      'prediction is wrong',
      'prediction incorrect',
      'that was wrong',
      'was wrong',
      'not correct',
      'incorrect prediction',
      'actually opened',
      'opened instead',
      'wrong prediction',
    ]);

    final isCorrect = _containsAny(q, [
      'prediction was correct',
      'prediction is correct',
      'prediction was right',
      'that was right',
      'correct prediction',
      'accurate prediction',
      'good prediction',
    ]);

    if (isWrong || isCorrect) {
      String? actualApp;
      if (q.contains('actually opened') || q.contains('opened instead') || q.contains('i opened')) {
        actualApp = _extractAppName(raw);
      }
      return ParsedIntent(
        type: ChatIntentType.predictionFeedback,
        rawText: raw,
        isFeedbackCorrect: isCorrect,
        actualApp: actualApp,
        appName: _extractAppName(raw),
      );
    }
    return null;
  }

  static ParsedIntent? _parseSchedulerAdd(String q, String raw) {
    if (!_containsAny(q, ['stop prediction', 'pause prediction', 'block prediction', 'don\'t predict', 'dont predict', 'no prediction', 'prevent prediction', 'create schedule', 'add schedule', 'pause until'])) {
      return null;
    }

    // Check "until X" pattern (e.g. "stop predictions until 5 PM")
    final untilMatch = RegExp(r'until\s+(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)', caseSensitive: false).firstMatch(q);
    if (untilMatch != null) {
      final now = TimeOfDay.now();
      final end = _parseTimeString(untilMatch.group(1)!);
      if (end != null) {
        return ParsedIntent(
          type: ChatIntentType.schedulerAdd,
          rawText: raw,
          dayOfWeek: DateTime.now().weekday, // Today
          startTime: now,
          endTime: end,
        );
      }
    }

    // Check "from X to Y" pattern (e.g. "from 10 PM to 7 AM")
    final fromToMatch = RegExp(
      r'(?:from|between)\s+(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)\s+(?:to|and|-)\s+(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)',
      caseSensitive: false,
    ).firstMatch(q);

    if (fromToMatch != null) {
      final start = _parseTimeString(fromToMatch.group(1)!);
      final end = _parseTimeString(fromToMatch.group(2)!);
      if (start != null && end != null) {
        final day = _extractDayOfWeek(q);
        return ParsedIntent(
          type: ChatIntentType.schedulerAdd,
          rawText: raw,
          dayOfWeek: day,
          startTime: start,
          endTime: end,
        );
      }
    }

    // Check "tonight"
    if (q.contains('tonight')) {
      return ParsedIntent(
        type: ChatIntentType.schedulerAdd,
        rawText: raw,
        dayOfWeek: DateTime.now().weekday,
        startTime: const TimeOfDay(hour: 22, minute: 0), // 10:00 PM
        endTime: const TimeOfDay(hour: 7, minute: 0),   // 07:00 AM
      );
    }

    return null;
  }

  static TimeOfDay? _parseTimeString(String str) {
    final s = str.trim().toLowerCase();
    final isPm = s.contains('pm');
    final isAm = s.contains('am');
    final clean = s.replaceAll('am', '').replaceAll('pm', '').trim();

    final parts = clean.split(':');
    int hour = int.tryParse(parts[0]) ?? 0;
    int minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

    if (isPm && hour < 12) hour += 12;
    if (isAm && hour == 12) hour = 0;

    if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
      return TimeOfDay(hour: hour, minute: minute);
    }
    return null;
  }

  static int _extractDayOfWeek(String q) {
    if (q.contains('every day') || q.contains('daily') || q.contains('everyday')) return 0;
    if (q.contains('monday') || q.contains('mon')) return 1;
    if (q.contains('tuesday') || q.contains('tue')) return 2;
    if (q.contains('wednesday') || q.contains('wed')) return 3;
    if (q.contains('thursday') || q.contains('thu')) return 4;
    if (q.contains('friday') || q.contains('fri')) return 5;
    if (q.contains('saturday') || q.contains('sat')) return 6;
    if (q.contains('sunday') || q.contains('sun')) return 7;
    return 0; // default to everyday
  }

  static String? _extractAppName(String text) {
    const knownApps = [
      'Microsoft Edge', 'Edge', 'Google Chrome', 'Chrome', 'Visual Studio Code',
      'VS Code', 'VSCode', 'Spotify', 'Slack', 'Discord', 'Firefox',
      'Excel', 'Word', 'PowerPoint', 'Zoom', 'Steam', 'Terminal',
      'Notepad++', 'Photoshop', 'OBS', 'Teams', 'Outlook', 'File Explorer',
    ];
    for (final app in knownApps) {
      if (text.toLowerCase().contains(app.toLowerCase())) {
        return app;
      }
    }
    return null;
  }

  static String? _extractScheduleId(String q) {
    final match = RegExp(r'#?([a-f0-9\-]{8,36})', caseSensitive: false).firstMatch(q);
    return match?.group(1);
  }

  static String? _extractSettingKey(String q) {
    if (q.contains('ram')) return 'auto_ram_clear';
    if (q.contains('safety') || q.contains('temperature')) return 'safety_protocol';
    if (q.contains('cloud') || q.contains('sync')) return 'auto_cloud_sync';
    if (q.contains('threshold') || q.contains('confidence')) return 'min_confidence';
    if (q.contains('retention') || q.contains('data')) return 'data_retention';
    return null;
  }

  static bool _containsAny(String q, List<String> terms) {
    return terms.any((term) => q.contains(term));
  }
}
