// ============================================================
//  services/chatbot/chat_intent_service.dart
//  Intent classification and entity extraction for the ZARI
//  assistant. Works offline, in English, Roman Urdu / Hinglish,
//  Urdu script and Hindi: each topic has weighted cue words in
//  every language, so a question asked in other words still lands
//  on the right topic. Commands with details (schedules, feedback,
//  green mode on/off, open an app) are parsed first.
// ============================================================

import 'package:flutter/material.dart';
import '../../models/chat_intent.dart';

class ChatIntentService {
  static ParsedIntent parse(String input) {
    final raw = input.trim();
    final q = raw.toLowerCase();
    final t = _Text(q);
    final lang = detectLanguage(raw);
    ParsedIntent make(ChatIntentType type, {double confidence = 1.0}) => ParsedIntent(
          type: type, rawText: raw, lang: lang, confidence: confidence,
          appName: _extractAppName(raw), settingKey: _extractSettingKey(q));

    // ── 1. Commands with details ─────────────────────────────
    final feedback = _parseFeedback(t, raw, lang);
    if (feedback != null) return feedback;

    final schedAdd = _parseSchedulerAdd(t, q, raw, lang);
    if (schedAdd != null) return schedAdd;

    final green = t.any(_greenWords);
    if (green && t.any(_offWords)) return make(ChatIntentType.greenModeDisable);
    if (green && t.any(_onWords)) return make(ChatIntentType.greenModeEnable);

    if (t.any(_scheduleWords) && t.any(_removeWords)) {
      return ParsedIntent(type: ChatIntentType.schedulerRemove, rawText: raw, lang: lang, scheduleId: _extractScheduleId(q));
    }

    // "open spotify", "spotify kholo", "chrome chalao"
    final app = _extractAppName(raw);
    if (app != null && t.any(_openWords) && !t.any(_whyWords)) return make(ChatIntentType.openApp);

    // ── 2. "Why" questions about a prediction or a missing preload ──
    final why = t.any(_whyWords);
    if (why && t.any(_preloadWords) && t.any(_notWords)) return make(ChatIntentType.safetyExplanation);
    if ((why || t.any(_explainWords)) && t.any(_predictWords)) return make(ChatIntentType.predictionExplanation);

    // ── 3. Topics, scored ────────────────────────────────────
    ChatIntentType? best;
    double bestScore = 0;
    for (final (type, cues) in _topics) {
      final s = t.score(cues);
      if (s > bestScore) {
        bestScore = s;
        best = type;
      }
    }
    if (best != null && bestScore >= 1) {
      return make(best, confidence: (bestScore / 4).clamp(0.25, 1.0));
    }
    return make(ChatIntentType.generalQuestion, confidence: 0);
  }

  /// Reply language: Urdu script -> urdu; Roman Urdu / Hindi words or Devanagari -> roman; else english.
  static ChatLang detectLanguage(String text) {
    if (RegExp(r'[؀-ۿ]').hasMatch(text)) return ChatLang.urdu;
    if (RegExp(r'[ऀ-ॿ]').hasMatch(text)) return ChatLang.roman;
    final words = _Text(text.toLowerCase());
    final hits = _romanMarkers.where(words.has).length;
    return hits >= 1 ? ChatLang.roman : ChatLang.english;
  }

  // ── Cue lists ──────────────────────────────────────────────
  // A cue matches a whole word, a phrase (has a space) or a word prefix (ends with *).
  static const _romanMarkers = [
    'kya', 'kia', 'hai', 'hain', 'ho', 'kaise', 'kese', 'kaisa', 'kesa', 'kyun', 'kyu', 'kyon', 'mera', 'meri',
    'mere', 'mujhe', 'batao', 'bata', 'karo', 'kro', 'kar', 'kitna', 'kitni', 'kitne', 'nahi', 'nhi', 'aur',
    'abhi', 'kab', 'kaun', 'kon', 'konsa', 'wala', 'wali', 'tha', 'thi', 'raha', 'rahi', 'yeh', 'ye', 'woh',
    'hoga', 'hogi', 'chahiye', 'kahan', 'kidhar', 'acha', 'accha', 'bhai', 'yaar', 'jee', 'ji',
  ];

  static const _whyWords = ['why', 'kyun', 'kyu', 'kyon', 'kiun', 'wajah', 'reason', 'کیوں', 'وجہ', 'क्यों', 'कारण', 'how come'];
  static const _explainWords = ['explain', 'samjhao', 'samjha', 'how did you', 'how was', 'logic', 'وضاحت', 'समझाओ'];
  static const _notWords = ['not', "didn't", 'didnt', "don't", 'dont', "isn't", 'nahi', 'nhi', 'na', 'blocked', 'block*', 'paused',
    'stopped', 'rok*', 'ruk*', 'نہیں', 'नहीं'];
  static const _predictWords = ['predict*', 'guess*', 'suggest*', 'pick*', 'chose', 'choose', 'anuman', 'پیشگوئی', 'پیش گوئی', 'अनुमान'];
  static const _preloadWords = ['preload*', 'pre-load*', 'warm*', 'load*', 'پری لوڈ', 'प्रीलोड'];
  static const _greenWords = ['green', 'eco', 'power saving', 'battery saving', 'battery saver', 'گرین', 'ग्रीन'];
  static const _onWords = ['turn on', 'switch on', 'enable', 'activate', 'start', 'on karo', 'on kar', 'on kr', 'on kardo',
    'chalu', 'chala do', 'laga do', 'shuru', 'آن کرو', 'چلاؤ', 'चालू'];
  static const _offWords = ['turn off', 'switch off', 'disable', 'deactivate', 'stop', 'off karo', 'off kar', 'off kr',
    'band', 'bund', 'hata do', 'hatao', 'بند', 'बंद'];
  static const _scheduleWords = ['schedule*', 'quiet hour*', 'quiet time', 'timing', 'شیڈول', 'शेड्यूल'];
  static const _removeWords = ['remove', 'delete', 'cancel', 'clear', 'hatao', 'hata do', 'khatam', 'mitao', 'ہٹاؤ', 'ختم', 'हटाओ'];
  static const _openWords = ['open', 'launch', 'start', 'run', 'kholo', 'khol do', 'khol', 'chalao', 'chala do', 'چلاؤ',
    'کھولو', 'खोलो'];

  /// Topic -> weighted cues (weight 3 = the topic's own words, 1 = supporting words).
  static final List<(ChatIntentType, Map<String, double>)> _topics = [
    (ChatIntentType.modelStatus, {
      'accura*': 3, 'accuracy': 3, 'how good': 2, 'how well': 2, 'precision': 2, 'trained': 3, 'train*': 2,
      'retrain*': 3, 'model': 2, 'dataset': 3, 'training': 3, 'learning status': 3, 'hit rate': 3, 'score': 1,
      'sahi': 1, 'durust': 3, 'kitna sahi': 3, 'kitni sahi': 3, 'درست': 3, 'درستگی': 3, 'ایکوریسی': 3, 'ماڈل': 2,
      'सटीक': 3, 'सटीकता': 3, 'मॉडल': 2, 'percent': 1, 'performance': 1,
    }),
    (ChatIntentType.nextApp, {
      'next': 3, 'agla': 3, 'agli': 3, 'agle': 3, 'aage': 1, 'baad': 1, 'what will i open': 4, 'which app': 2,
      'kaun sa app': 3, 'konsa app': 3, 'kon sa app': 3, 'predict*': 1, 'prediction': 1, 'guess': 2, 'forecast': 2,
      'اگلا': 3, 'اگلی': 3, 'अगला': 3, 'अगली': 3, 'now': 1, 'abhi': 1,
    }),
    (ChatIntentType.predictionHistory, {
      'history': 3, 'today': 2, 'aaj': 2, 'yesterday': 2, 'past': 2, 'previous': 2, 'pichl*': 2, 'log': 1,
      'list': 1, 'how many prediction*': 4, 'kitni prediction*': 4, 'records': 1, 'what did you predict': 4,
      'تاریخ': 2, 'آج': 2, 'इतिहास': 3, 'आज': 2,
    }),
    (ChatIntentType.preloadStatus, {
      'preload*': 3, 'pre-load*': 3, 'warm*': 3, 'in memory': 3, 'in ram': 3, 'ready': 2, 'loaded': 2, 'tayyar': 3,
      'tayar': 3, 'pehle se': 2, 'تیار': 3, 'پری لوڈ': 3, 'प्रीलोड': 3, 'तैयार': 3,
    }),
    (ChatIntentType.preloadRule, {
      'threshold': 4, 'floor': 4, 'rule': 2, 'when does': 2, 'kab': 1, 'how many apps': 4, 'kitne app*': 4,
      'confidence': 2, 'minimum': 2, 'limit': 1, '85': 2, '10%': 2, 'حد': 2, 'सीमा': 2,
    }),
    (ChatIntentType.notifications, {
      'notification*': 3, 'notify': 3, 'toast*': 3, 'alert*': 3, 'popup': 2, 'pop up': 2, 'message': 1,
      'نوٹیفکیشن': 3, 'اطلاع': 3, 'सूचना': 3, 'नोटिफिकेशन': 3,
    }),
    (ChatIntentType.zombies, {
      'zombie*': 3, 'hung': 3, 'stuck': 3, 'not responding': 3, 'frozen': 3, 'freeze': 2, 'atka': 3, 'atki': 3,
      'latka': 2, 'زومبی': 3, 'अटका': 3,
    }),
    (ChatIntentType.systemStatus, {
      'ram': 3, 'memory': 2, 'cpu': 3, 'temp*': 3, 'heat': 3, 'hot': 2, 'garam': 3, 'garmi': 3, 'battery': 3,
      'charg*': 2, 'system': 2, 'computer': 2, 'pc': 2, 'laptop': 2, 'health': 2, 'status': 1, 'slow': 2,
      'kaisa chal': 3, 'kesa chal': 3, 'how is my': 3, 'ریم': 3, 'بیٹری': 3, 'کمپیوٹر': 2, 'درجہ حرارت': 3,
      'सिस्टम': 2, 'बैटरी': 3, 'तापमान': 3, 'कंप्यूटर': 2,
    }),
    (ChatIntentType.safetyExplanation, {
      'safety': 3, 'safe': 2, 'guard': 3, 'protect*': 2, 'blocked': 2, 'paused': 2, 'hifazat': 3, 'حفاظت': 3, 'सुरक्षा': 3,
    }),
    (ChatIntentType.greenModeStatus, {
      'green': 3, 'eco': 3, 'power saving': 3, 'battery saving': 3, 'energy': 2, 'bijli': 2, 'گرین': 3, 'ग्रीन': 3,
    }),
    (ChatIntentType.schedulerView, {
      'schedule*': 3, 'quiet': 3, 'timing': 2, 'predictions allowed': 3, 'blocked hours': 3, 'waqt': 1,
      'شیڈول': 3, 'शेड्यूल': 3,
    }),
    (ChatIntentType.settingsExplanation, {
      'setting*': 3, 'auto ram': 3, 'cloud sync': 3, 'sync': 2, 'retention': 3, 'privacy': 2, 'option*': 1,
      'سیٹنگ': 3, 'सेटिंग': 3,
    }),
    (ChatIntentType.zariHelp, {
      'zari': 2, 'what is': 1, 'how does': 1, 'how it works': 3, 'kaise kaam': 3, 'kese kaam': 3, 'about': 1,
      'data collect*': 3, 'stored': 2, 'firebase': 2, 'zero latency': 3, 'زاری': 2, 'ज़ारी': 2,
    }),
    (ChatIntentType.greeting, {
      'hi': 3, 'hello': 3, 'hey': 3, 'salam': 3, 'assalam*': 3, 'aoa': 3, 'how are you': 3, 'kaise ho': 3,
      'kese ho': 3, 'kaisi ho': 3, 'good morning': 3, 'good evening': 3, 'سلام': 3, 'नमस्ते': 3,
    }),
    (ChatIntentType.thanks, {
      'thanks': 3, 'thank*': 3, 'shukriya': 3, 'shukria': 3, 'jazak*': 3, 'شکریہ': 3, 'धन्यवाद': 3, 'great': 1, 'nice': 1,
    }),
    (ChatIntentType.help, {
      'help': 3, 'what can you do': 4, 'kya kar sakte': 4, 'kya kr sakte': 4, 'madad': 3, 'commands': 3,
      'مدد': 3, 'मदद': 3, 'features': 2,
    }),
  ];

  // ── Detail parsers ─────────────────────────────────────────

  static ParsedIntent? _parseFeedback(_Text t, String raw, ChatLang lang) {
    final isWrong = t.any(const [
      'prediction was wrong', 'prediction is wrong', 'prediction incorrect', 'that was wrong', 'was wrong',
      'not correct', 'incorrect prediction', 'actually opened', 'opened instead', 'wrong prediction',
      'galat tha', 'ghalat tha', 'galat thi', 'ghalat thi', 'galat prediction', 'غلط تھا', 'गलत था',
    ]);
    final isCorrect = t.any(const [
      'prediction was correct', 'prediction is correct', 'prediction was right', 'that was right',
      'correct prediction', 'accurate prediction', 'good prediction', 'sahi tha', 'sahi thi', 'theek tha',
      'درست تھا', 'صحیح تھا', 'सही था',
    ]);
    if (!isWrong && !isCorrect) return null;
    String? actualApp;
    if (t.any(const ['actually opened', 'opened instead', 'i opened', 'maine khola', 'khola tha'])) {
      actualApp = _extractAppName(raw);
    }
    return ParsedIntent(
      type: ChatIntentType.predictionFeedback,
      rawText: raw,
      lang: lang,
      isFeedbackCorrect: isCorrect && !isWrong,
      actualApp: actualApp,
      appName: _extractAppName(raw),
    );
  }

  static ParsedIntent? _parseSchedulerAdd(_Text t, String q, String raw, ChatLang lang) {
    if (!t.any(const [
      'stop prediction*', 'pause prediction*', 'block prediction*', "don't predict", 'dont predict', 'no prediction*',
      'prevent prediction*', 'create schedule', 'add schedule', 'pause until', 'prediction band', 'predictions band',
      'prediction rok*', 'predictions rok*', 'quiet hours',
    ])) {
      return null;
    }

    final untilMatch = RegExp(r'(?:until|tak)\s+(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)', caseSensitive: false).firstMatch(q)
        ?? RegExp(r'(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)\s+(?:baje\s+)?tak', caseSensitive: false).firstMatch(q);
    if (untilMatch != null) {
      final end = _parseTimeString(untilMatch.group(1)!);
      if (end != null) {
        return ParsedIntent(
          type: ChatIntentType.schedulerAdd, rawText: raw, lang: lang,
          dayOfWeek: DateTime.now().weekday, startTime: TimeOfDay.now(), endTime: end,
        );
      }
    }

    final fromTo = RegExp(
      r'(?:from|between)?\s*(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)\s+(?:to|and|-|se)\s+(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)',
      caseSensitive: false,
    ).firstMatch(q);
    if (fromTo != null) {
      final start = _parseTimeString(fromTo.group(1)!);
      final end = _parseTimeString(fromTo.group(2)!);
      if (start != null && end != null) {
        return ParsedIntent(
          type: ChatIntentType.schedulerAdd, rawText: raw, lang: lang,
          dayOfWeek: _extractDayOfWeek(q), startTime: start, endTime: end,
        );
      }
    }

    if (t.any(const ['tonight', 'aaj raat', 'raat ko'])) {
      return ParsedIntent(
        type: ChatIntentType.schedulerAdd, rawText: raw, lang: lang,
        dayOfWeek: DateTime.now().weekday,
        startTime: const TimeOfDay(hour: 22, minute: 0),
        endTime: const TimeOfDay(hour: 7, minute: 0),
      );
    }
    return null;
  }

  static TimeOfDay? _parseTimeString(String str) {
    final s = str.trim().toLowerCase();
    final isPm = s.contains('pm');
    final isAm = s.contains('am');
    final parts = s.replaceAll('am', '').replaceAll('pm', '').trim().split(':');
    var hour = int.tryParse(parts[0]) ?? 0;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    if (isPm && hour < 12) hour += 12;
    if (isAm && hour == 12) hour = 0;
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59 ? TimeOfDay(hour: hour, minute: minute) : null;
  }

  static int _extractDayOfWeek(String q) {
    final t = _Text(q);
    if (t.any(const ['every day', 'daily', 'everyday', 'roz', 'rozana', 'har din'])) return 0;
    const days = [
      ['monday', 'mon', 'peer', 'pir'], ['tuesday', 'tue', 'mangal'], ['wednesday', 'wed', 'budh'],
      ['thursday', 'thu', 'jumerat'], ['friday', 'fri', 'jumma', 'juma'], ['saturday', 'sat', 'hafta', 'shanivar'],
      ['sunday', 'sun', 'itwar', 'itwaar'],
    ];
    for (var i = 0; i < days.length; i++) {
      if (t.any(days[i])) return i + 1;
    }
    return 0;
  }

  static const knownApps = [
    'Microsoft Edge', 'Edge', 'Google Chrome', 'Chrome', 'Visual Studio Code', 'VS Code', 'VSCode', 'Spotify',
    'Slack', 'Discord', 'Firefox', 'Excel', 'Word', 'PowerPoint', 'Zoom', 'Steam', 'Terminal', 'Notepad++',
    'Notepad', 'Photoshop', 'OBS', 'Teams', 'Outlook', 'File Explorer', 'WhatsApp', 'Android Studio', 'Telegram',
  ];

  static String? _extractAppName(String text) {
    final t = _Text(text.toLowerCase());
    for (final app in knownApps) {
      if (t.has(app.toLowerCase())) return app;
    }
    return null;
  }

  static String? _extractScheduleId(String q) =>
      RegExp(r'#?([a-f0-9\-]{8,36})', caseSensitive: false).firstMatch(q)?.group(1);

  static String? _extractSettingKey(String q) {
    if (q.contains('auto ram')) return 'auto_ram_clear';
    if (q.contains('safety') || q.contains('temperature')) return 'safety_protocol';
    if (q.contains('cloud') || q.contains('sync')) return 'auto_cloud_sync';
    if (q.contains('threshold') || q.contains('confidence')) return 'min_confidence';
    if (q.contains('retention')) return 'data_retention';
    return null;
  }
}

/// Lower-cased text split into words, for whole-word, phrase and prefix matching.
class _Text {
  final String padded;
  final List<String> words;
  _Text(String lower)
      : padded = ' ${lower.replaceAll(RegExp(r"[^\p{L}\p{M}\p{N}'%+\- ]", unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()} ',
        words = lower.split(RegExp(r"[^\p{L}\p{M}\p{N}'%+\-]+", unicode: true)).where((w) => w.isNotEmpty).toList();

  bool has(String cue) {
    if (cue.endsWith('*')) {
      final stem = cue.substring(0, cue.length - 1);
      return stem.contains(' ') ? padded.contains(' $stem') : words.any((w) => w.startsWith(stem));
    }
    return padded.contains(' $cue ');
  }

  bool any(List<String> cues) => cues.any(has);

  double score(Map<String, double> cues) {
    var s = 0.0;
    cues.forEach((cue, w) {
      if (has(cue)) s += w;
    });
    return s;
  }
}
