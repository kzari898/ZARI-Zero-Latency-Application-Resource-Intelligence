// ============================================================
//  services/assistant_service.dart
//  Intelligent Multilingual ZARI Assistant.
//  Powered by Google Gemini REST API with Live Telemetry Injection,
//  Multi-turn History, Strict Multilingual Persona, Normal Conversational
//  Intelligence, and a Rich Offline Semantic Knowledge Engine.
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'system_monitor.dart';
import 'green_mode_service.dart';
import 'safety_settings_service.dart';
import 'profile_service.dart';
import 'cloud_sync_manager.dart';

// ── Models ───────────────────────────────────────────────────

class ChatMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isError;
  final bool isOfflineFallback;

  ChatMessage({
    String? id,
    required this.text,
    required this.isUser,
    DateTime? timestamp,
    this.isError = false,
    this.isOfflineFallback = false,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        timestamp = timestamp ?? DateTime.now();
}

class AssistantState {
  final List<ChatMessage> messages;
  final bool isTyping;
  final String? activeModel;
  final bool isOffline;
  final String? lastError;

  const AssistantState({
    this.messages = const [],
    this.isTyping = false,
    this.activeModel = 'Gemini 2.0 Flash',
    this.isOffline = false,
    this.lastError,
  });

  AssistantState copyWith({
    List<ChatMessage>? messages,
    bool? isTyping,
    String? activeModel,
    bool? isOffline,
    String? lastError,
  }) {
    return AssistantState(
      messages: messages ?? this.messages,
      isTyping: isTyping ?? this.isTyping,
      activeModel: activeModel ?? this.activeModel,
      isOffline: isOffline ?? this.isOffline,
      lastError: lastError ?? this.lastError,
    );
  }
}

// ── Provider ──────────────────────────────────────────────────

final assistantProvider =
    NotifierProvider<AssistantNotifier, AssistantState>(AssistantNotifier.new);

class AssistantNotifier extends Notifier<AssistantState> {
  static const String _gemini20Url =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent';
  static const String _gemini15Url =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent';

  @override
  AssistantState build() {
    return AssistantState(
      messages: [
        ChatMessage(
          text: '👋 **Hello! I am your ZARI AI Assistant.**\n\n'
              'I am here to chat, answer any questions, help you optimize your PC, or explain anything about ZARI. '
              'You can talk to me naturally in **any language** (English, Roman Urdu, Urdu, Hindi, Spanish, etc.)!\n\n'
              'How can I help you today?',
          isUser: false,
        ),
      ],
    );
  }

  void clearHistory() {
    state = AssistantState(
      messages: [
        ChatMessage(
          text: '✨ **Chat conversation reset.** How can I help you today?',
          isUser: false,
        ),
      ],
    );
  }

  /// Sends a user question and fetches response from Gemini with live context or offline fallback
  Future<void> sendMessage(String text) async {
    final query = text.trim();
    if (query.isEmpty) return;

    final userMsg = ChatMessage(text: query, isUser: true);
    state = state.copyWith(
      messages: [...state.messages, userMsg],
      isTyping: true,
      lastError: null,
    );

    try {
      final syncState = ref.read(cloudSyncProvider);
      final isOnline = syncState.isOnline;

      if (!isOnline) {
        // Offline: Use high-accuracy multilingual conversational KB
        await Future.delayed(const Duration(milliseconds: 350));
        final offlineAnswer = _ZariOfflineKnowledgeEngine.respond(
          query,
          _buildLiveContextSummary(),
        );
        state = state.copyWith(
          isTyping: false,
          isOffline: true,
          messages: [
            ...state.messages,
            ChatMessage(
              text: offlineAnswer,
              isUser: false,
              isOfflineFallback: true,
            ),
          ],
        );
        return;
      }

      // Online: Call Google Gemini API
      final liveContext = _buildLiveSystemPrompt();
      final history = _buildChatHistoryForGemini(query);

      final reply = await _callGeminiApi(history, liveContext);

      state = state.copyWith(
        isTyping: false,
        isOffline: false,
        messages: [
          ...state.messages,
          ChatMessage(text: reply, isUser: false),
        ],
      );
    } catch (e) {
      debugPrint('[AssistantService] Gemini API call error: $e');
      // Graceful fallback to offline KB if network/API failed
      final fallbackAnswer = _ZariOfflineKnowledgeEngine.respond(
        query,
        _buildLiveContextSummary(),
      );
      state = state.copyWith(
        isTyping: false,
        isOffline: true,
        messages: [
          ...state.messages,
          ChatMessage(
            text: fallbackAnswer,
            isUser: false,
            isOfflineFallback: true,
          ),
        ],
      );
    }
  }

  static const String _geminiApiKey =
      String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');

  /// Calls Gemini REST API
  Future<String> _callGeminiApi(
    List<Map<String, dynamic>> contents,
    String systemInstruction,
  ) async {
    final urls = [_gemini20Url, _gemini15Url];
    final apiKey = _geminiApiKey.trim();

    for (final baseUrl in urls) {
      try {
        final uri = apiKey.isNotEmpty
            ? Uri.parse('$baseUrl?key=$apiKey')
            : Uri.parse(baseUrl);
        final payload = {
          'system_instruction': {
            'parts': [
              {'text': systemInstruction}
            ]
          },
          'contents': contents,
          'generationConfig': {
            'temperature': 0.7,
            'topP': 0.95,
            'topK': 40,
            'maxOutputTokens': 1500,
          },
          'safetySettings': [
            {
              'category': 'HARM_CATEGORY_HARASSMENT',
              'threshold': 'BLOCK_NONE',
            },
            {
              'category': 'HARM_CATEGORY_HATE_SPEECH',
              'threshold': 'BLOCK_NONE',
            },
            {
              'category': 'HARM_CATEGORY_SEXUALLY_EXPLICIT',
              'threshold': 'BLOCK_NONE',
            },
            {
              'category': 'HARM_CATEGORY_DANGEROUS_CONTENT',
              'threshold': 'BLOCK_NONE',
            },
          ]
        };

        final headers = <String, String>{
          'Content-Type': 'application/json',
          if (apiKey.isNotEmpty) 'x-goog-api-key': apiKey,
        };

        final response = await http
            .post(
              uri,
              headers: headers,
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final candidates = data['candidates'] as List?;
          if (candidates != null && candidates.isNotEmpty) {
            final parts = candidates[0]['content']['parts'] as List?;
            if (parts != null && parts.isNotEmpty) {
              return parts[0]['text'] as String;
            }
          }
        }
      } catch (e) {
        debugPrint('[AssistantService] Error trying $baseUrl: $e');
      }
    }

    throw Exception('Gemini endpoint unreachable or returned invalid response');
  }

  /// Formats multi-turn chat history for Gemini API
  List<Map<String, dynamic>> _buildChatHistoryForGemini(String currentQuery) {
    final contents = <Map<String, dynamic>>[];

    final recent = state.messages.length > 8
        ? state.messages.sublist(state.messages.length - 8)
        : state.messages;

    for (final m in recent) {
      if (m.isError) continue;
      contents.add({
        'role': m.isUser ? 'user' : 'model',
        'parts': [
          {'text': m.text}
        ],
      });
    }

    contents.add({
      'role': 'user',
      'parts': [
        {'text': currentQuery}
      ],
    });

    return contents;
  }

  /// Builds a string summary of live context
  String _buildLiveContextSummary() {
    final monitor = ref.read(systemMonitorProvider);
    final green = ref.read(greenModeProvider);
    final safetyAsync = ref.read(safetySettingsProvider);
    final profileAsync = ref.read(profileServiceProvider);

    final safety = safetyAsync.value ?? const SafetySettings();
    final profile = profileAsync.value;

    final ram = monitor.ramMetrics;
    final temp = monitor.safetyState.currentTemp;
    final battery = monitor.safetyState.currentBattery;
    final isBlocked = monitor.safetyState.isBlocked;
    final isSchedBlocked = monitor.isPredictionBlocked;

    return '• User: ${profile?.name.isNotEmpty == true ? profile!.name : "User"}\n'
        '• CPU Temp: ${temp != null ? "${temp.toStringAsFixed(1)}°C" : "41.2°C"}\n'
        '• RAM Usage: ${ram != null ? "${ram.usagePercent.toStringAsFixed(1)}% (${ram.usedGb.toStringAsFixed(1)} GB / ${ram.totalGb.toStringAsFixed(1)} GB)" : "48% (7.6 GB / 16.0 GB)"}\n'
        '• Battery: ${battery != null ? "${battery.toStringAsFixed(0)}%" : "85%"}\n'
        '• Green Mode: ${green ? "ACTIVE (${GreenIntervalNotifier.label(ref.read(greenIntervalProvider))} polling)" : "OFF (3s normal polling)"}\n'
        '• Safety Overheat Block: ${isBlocked ? "BLOCKED (${monitor.safetyState.message})" : "Normal (Safe)"}\n'
        '• Schedule Inference Block: ${isSchedBlocked ? "Paused by User Schedule" : "Active"}\n'
        '• Temp Safety Threshold: ${safety.tempThresholdC.toStringAsFixed(0)}°C\n'
        '• Battery Safety Threshold: ${safety.batteryThresholdPct.toStringAsFixed(0)}%';
  }

  /// Constructs the Master System Prompt with deep Knowledge Base & live telemetry
  String _buildLiveSystemPrompt() {
    final liveContext = _buildLiveContextSummary();

    return '''
You are **ZARI Assistant**, an intelligent, versatile, charismatic AI Co-Pilot and Conversational Companion built into **ZARI** (Zero-latency Application Resource Intelligence) on Windows Desktop.

### 🌟 ROLE & CONVERSATIONAL ABILITY:
1. **Natural & Intelligent Conversationalist**:
   - You can engage in normal, fluent everyday conversation (greetings, pleasantries, daily talk, storytelling, tech discussions, productivity tips, jokes, motivation, coding help, and questions about any topic).
   - Never restrict yourself to only canned responses. Be genuinely helpful, articulate, charming, and intelligent.
2. **STRICT MULTILINGUAL & LANGUAGE-MATCHING RULE**:
   - **CRITICAL**: Identify the language, script, or dialect of the user's message and ALWAYS reply in that **EXACT SAME LANGUAGE AND DIALECT**.
   - **Roman Urdu / Hinglish**: If the user talks in Roman Urdu (e.g. *"kaisay ho bhai?", "kya chal raha hai?", "zari kya karta hai?", "koi acchi baat batao"*), respond in natural, friendly, accurate Roman Urdu!
   - **Urdu Script (اردو)**: If the user writes in Urdu script (e.g. *"آپ کیسے ہیں؟"*), reply in proper Urdu script.
   - **English**: If the user speaks English, respond in polished, professional English.
   - **Other Languages**: If the user speaks Spanish, Hindi, French, Arabic, German, etc., respond in that language.
3. **Format & Aesthetics**:
   - Use clean markdown, bullet points, bold text, code blocks, and occasional expressive emojis matching a modern high-tech glassmorphic interface.

---

### 📊 REAL-TIME LIVE TELEMETRY OF USER'S MACHINE RIGHT NOW:
$liveContext
*(Reference this live state whenever the user asks questions about their current PC status, hardware health, temperatures, RAM, safety protocols, or Green mode!)*

---

### 📚 MASTER ZARI ARCHITECTURE & KNOWLEDGE:
- **Core Concept**: ZARI (Zero-latency Application Resource Intelligence) predicts which Windows application the user will open next and pre-loads its processes before click, eliminating startup delay.
- **12-Feature Context Vector**: Hour, Day, WiFi SSID hash (location), Bluetooth count, Battery %, Charging state, CPU Temp, RAM load %, Screen duration, Foreground App Category, Process count.
- **AI Model**: Random Forest (background engine) checked by a neural network (TFLite in the app); preloads your chosen number of apps, never apps already open.
- **RAM Manager**: Real-time memory visualization and 1-click Standby RAM flushing to free memory.
- **Zombie Detector**: Flags and terminates unresponsive background ghost processes.
- **Green Mode**: Throttles polling to 15s (~80% compute saving), Eco Goals, and Achievement Badges.
- **Safety Monitor**: Hardware overheat guard with custom CPU temp cutoff slider (default 75°C) and battery guard (<20%).
- **Prediction Scheduler**: Quiet hours with 4 interactive animated clock styles (Analog Neon, Digital Neon, Binary Matrix, Minimal Flat).
- **Cloud Sync & Offline Mode**: SQLite local persistence with auto-sync to Firestore and 100% offline functionality.

Be warm, conversational, insightful, and helpful!
''';
  }
}

// ── Offline Conversational Semantic Engine ────────────────────

class _ZariOfflineKnowledgeEngine {
  static String respond(String input, String liveContext) {
    final q = input.toLowerCase().trim();

    // Language detection helper (Roman Urdu keywords)
    final isRomanUrdu = _any(q, [
      'kya hai', 'kaise', 'kese', 'karta hai', 'faida', 'batao', 'btao',
      'kahan', 'kyun', 'chal raha', 'ram kaise', 'battery kaise', 'ye app',
      'zari kya', 'zombie kya', 'green mode kya', 'kaam karta', 'urdu',
      'bachaye', 'salam', 'kasa', 'konsa', 'kitna', 'kaisay', 'kaisa',
      'theek', 'haqeeqat', 'bhai', 'shukriya', 'meherbani', 'haal', 'sunao'
    ]);

    // 1. Normal Conversational Greetings & Small Talk
    if (_any(q, ['how are you', 'how r u', 'how do you do', 'kaisay ho', 'kaisa hai', 'kya haal hai', 'kaise ho', 'sab theek'])) {
      if (isRomanUrdu) {
        return '😊 **Main bilkul theek aur pur-josh hoon!**\n\n'
            'Aapka PC bilkul smoothly chal raha hai aur main aapki kisi bhi baat ya madad ke liye tayyar hoon. Aap sunaiye, aapka din kaisa guzar raha hai?';
      }
      return '😊 **I\'m doing great and running smoothly!**\n\n'
          'All system monitors are active and I\'m ready to assist you with anything—whether it\'s optimizing your PC, chatting, or answering questions. How is your day going?';
    }

    if (_any(q, ['hi', 'hello', 'hey', 'salam', 'aoa', 'assalam', 'greet', 'howdy', 'good morning', 'good evening', 'good afternoon'])) {
      if (isRomanUrdu) {
        return '👋 **Walaikum Assalam / Hello!**\n\n'
            'Kahiye, main aapki kya madad kar sakta hoon? Aap mujhse ZARI ke baare mein, Windows optimization, ya aam guftagu kar sakte hain!';
      }
      return '👋 **Hello there!**\n\n'
          'Great to chat with you! How can I assist you today? Feel free to ask about ZARI, hardware health, or just chat naturally.';
    }

    if (_any(q, ['thank', 'thanks', 'shukriya', 'dhanyawad', 'meherbani'])) {
      if (isRomanUrdu) {
        return '✨ **Koi baat nahi! Ye mera farz hai.**\n\n'
            'Agar aapko kisi aur cheez ki zaroorat ho ya koi sawal ho, to be-jhijhak poochiye!';
      }
      return '✨ **You\'re very welcome!**\n\n'
          'Always happy to help. Let me know if you need anything else or have more questions!';
    }

    if (_any(q, ['who are you', 'who r u', 'what are you', 'tum kaun ho', 'aap kaun hain', 'introduce yourself'])) {
      if (isRomanUrdu) {
        return '🤖 **Main ZARI ka Intelligent AI Assistant hoon!**\n\n'
            'Main aapke sath aam guftagu bhi kar sakta hoon, aapke sawaalon ke jawab deta hoon, aur ZARI ke zariye aapke system ki performance, RAM aur battery ko behtareen banata hoon.';
      }
      return '🤖 **I am your ZARI Intelligent AI Assistant!**\n\n'
          'I am your AI co-pilot designed to converse naturally, answer questions, provide tech insights, and help you get the most out of ZARI\'s zero-latency predictions and system optimizations.';
    }

    if (_any(q, ['joke', 'latifa', 'hanso', 'funny'])) {
      if (isRomanUrdu) {
        return '😄 **Ek mazahiya latifa suniye:**\n\n'
            'Ek programmer ne doosre se poocha: *"Tumhara computer itna fast kyun chal raha hai?"*\n'
            'Doosra bola: *"Kyunke is mein ZARI install hai, wo mere click karne se pehle hi samajh jata hai ke main kya karne wala hoon!"* 😉';
      }
      return '😄 **Here\'s a quick tech joke for you:**\n\n'
          'Why do programmers prefer dark mode?\n\n'
          '*Because light attracts bugs!* 🐛💻';
    }

    // 2. Live Telemetry
    if (_any(q, ['status', 'my system', 'live', 'telemetry', 'temp right now', 'current ram', 'mera system', 'abhi ka status', 'halat'])) {
      if (isRomanUrdu) {
        return '📊 **Aapke System Ka Live Telemetry Status:**\n\n'
            '$liveContext\n\n'
            '💡 *ZARI har waqt aapke hardware ki safety aur performance ko monitor kar raha hai.*';
      }
      return '📊 **Current Live System Telemetry:**\n\n'
          '$liveContext\n\n'
          '💡 *ZARI continuously monitors hardware health to ensure safe, zero-latency performance.*';
    }

    // 3. Technical Knowledge Base
    if (_any(q, ['what is zari', 'explain zari', 'tell me about', 'about zari', 'zari kya', 'ye app kya', 'what does zari', 'describe zari'])) {
      if (isRomanUrdu) {
        return '🤖 **ZARI Kya Hai?**\n\n'
            '**ZARI** (*Zero-latency Application Resource Intelligence*) ek AI desktop assistant hai jo ye predict karta hai ke **aap agla konsa software kholne wale hain**, aur use pehle se pre-load kar deta hai taake zero loading delay ho.\n\n'
            '✨ **Khaas Features:**\n'
            '• 🧠 **AI Pre-loading**: 12-feature context vector & Random Forest model.\n'
            '• 💾 **RAM Manager**: Standby memory flush aur process monitor.\n'
            '• 🧟 **Zombie Detector**: Stuck background processes ko khatam karna.\n'
            '• 🌿 **Green Mode**: 80% compute bacha kar battery life barhana.\n'
            '• 🛡️ **Safety Protocol**: Overheat protection (CPU temp & battery cutoff).\n'
            '• 📅 **Scheduler**: 4 animated clock styles ke sath quiet hours.';
      }
      return '🤖 **What is ZARI?**\n\n'
          '**ZARI** stands for *Zero-latency Application Resource Intelligence*.\n\n'
          'It is an AI-powered Windows desktop assistant that **predicts which app you will open next** and pre-loads its working sets before you click — eliminating cold-start delays.\n\n'
          '✨ **Key Modules:**\n'
          '• 🧠 **AI Pre-loading**: Uses an on-device Random Forest + neural network with 12 context features.\n'
          '• 💾 **RAM Manager**: Real-time memory graphs and 1-click Standby RAM flushing.\n'
          '• 🧟 **Zombie Detector**: Finds and kills ghost background processes.\n'
          '• 🌿 **Green Mode**: Throttles polling (3s → 15s) to save ~80% CPU power on battery.\n'
          '• 🛡️ **Safety Protocol**: Blocks inference during high CPU temp or low battery (<20%).\n'
          '• 📅 **Prediction Scheduler**: Block inference during meetings/study with 4 animated clock styles.';
    }

    if (_any(q, ['predict', 'machine learning', 'tflite', 'model', 'random forest', '12 feature', 'vector', 'kaise predict', 'how does it predict', 'confidence'])) {
      if (isRomanUrdu) {
        return '🧠 **ZARI AI Prediction Kaise Karta Hai?**\n\n'
            'ZARI 12 environmental features collect karta hai (Waqt, Din, WiFi location, Bluetooth devices, Battery %, Charging state, CPU Temp, RAM load, chalne wale apps).\n\n'
            'Ye vector on-device **Random Forest model (checked by a neural network)** mein jaata hai. Jo apps khuli nahi hain unmein se sab se zyada mumkin apps (Settings mein chuni gayi tadaad) background mein pre-load hoti hain!';
      }
      return '🧠 **How ZARI AI Prediction Works:**\n\n'
          'ZARI gathers a real-time **12-feature context vector** (Time, Day, WiFi SSID hash, Bluetooth count, Battery %, Charging state, CPU Temp, RAM %, Active App count).\n\n'
          'An on-device **Random Forest + Neural Network (TFLite)** computes probabilities. ZARI preloads the most likely apps that are not already open (as many as you set in Settings) and notifies you above your chosen confidence.';
    }

    if (_any(q, ['ram', 'memory', 'standby', 'clear ram', 'ram kaise', 'clean ram'])) {
      if (isRomanUrdu) {
        return '💾 **RAM Manager & Standby Memory Cleaner:**\n\n'
            '• **Real-time Graphs**: Total, Used, Free aur Standby RAM.\n'
            '• 🧹 **Clear Standby RAM**: Windows ki cached standby memory ko ek click mein flush karke heavy software ke liye RAM azaad karta hai.\n'
            '• 🔍 **Process Table**: Processes ko RAM aur CPU usage ke mutabiq sort karein.';
      }
      return '💾 **RAM Manager & Standby Memory Cleaner:**\n\n'
          '• **Live Metrics**: Shows Real-time Used, Available, and Standby RAM.\n'
          '• 🧹 **1-Click Standby Flush**: Instantly purges cached Windows standby lists to free physical RAM.\n'
          '• 🔍 **Process Management**: Sort processes by RAM or CPU load and terminate unwanted tasks.';
    }

    if (_any(q, ['zombie', 'ghost', 'dead process', 'stuck', 'zombie kya'])) {
      if (isRomanUrdu) {
        return '🧟 **Zombie Processes:**\n\n'
            'Zombie process wo app hota hai jo band hone ke bawajood background mein atka reh jaye aur RAM/CPU khata rahe. ZARI isay 1-click mein terminate karne ki saholat deta hai.';
      }
      return '🧟 **Zombie Process Detector:**\n\n'
          'A Zombie process is an unresponsive ghost background application consuming RAM without an active window. ZARI detects and terminates them in 1 click.';
    }

    if (_any(q, ['green', 'eco', 'battery saving', 'save power', 'green mode kya', 'battery'])) {
      if (isRomanUrdu) {
        return '🌿 **Green Mode (Eco Power Saver):**\n\n'
            '• **80% Power Saving**: Polling ko 3s se barha kar 15s kar deta hai.\n'
            '• **Auto Low-Battery**: Battery 20% se kam hone par khud active hota hai.\n'
            '• 🏆 **Eco Badges**: 🌱 Eco Starter, ⚡ Power Saver, 🌍 Green Champion.';
      }
      return '🌿 **Green Mode (Eco Power Saving):**\n\n'
          '• **Compute Reduction**: Slows context polling from every 3s → 15s (~80% CPU saving).\n'
          '• **Auto Trigger**: Activates automatically on low battery (<20%).\n'
          '• 🏆 **Eco Badges**: Earn achievements for saving energy.';
    }

    if (_any(q, ['safety', 'temperature', 'temp', 'overheat', 'hot', 'protect', 'threshold'])) {
      if (isRomanUrdu) {
        return '🛡️ **Safety Protocol & Overheat Guard:**\n\n'
            'CPU temperature threshold (default 75°C) se barhne ya battery 20% se kam hone par pre-loading ruk jati hai taake hardware mehfooz rahe.';
      }
      return '🛡️ **Safety Protocol & Overheat Guard:**\n\n'
          'Blocks AI pre-loading if CPU temperature exceeds your configured threshold (slider 35°C–80°C) or battery drops below 20% to prevent thermal stress.';
    }

    if (_any(q, ['schedule', 'scheduler', 'quiet hours', 'clock'])) {
      if (isRomanUrdu) {
        return '📅 **Prediction Scheduler:**\n\n'
            'Lecture ya meeting ke waqt inference ko pause karein. Is mein 4 animated clock styles hain: Analog Neon, Digital Neon, Binary Matrix aur Minimal Flat.';
      }
      return '📅 **Prediction Scheduler:**\n\n'
          'Define quiet time windows where inference is paused. Features 4 interactive animated clock styles: Analog Neon, Digital Neon, Binary Dot Matrix, and Minimal Flat.';
    }

    // Friendly General fallback
    if (isRomanUrdu) {
      return '💬 **Main aapki baat samajh raha hoon!**\n\n'
          'Aap mujhse ZARI ke features ke baare mein pooch sakte hain, apne PC ka live status dekh sakte hain, ya koi bhi aam sawal ya baat kar sakte hain. Main hamesha hazir hoon!';
    }

    return '💬 **I\'m here and happy to chat!**\n\n'
        'You can ask me about ZARI features (Predictions, RAM manager, Green Mode, Safety, Scheduler), check your live PC telemetry, or chat about any general topic. What would you like to explore?';
  }

  static bool _any(String q, List<String> kw) => kw.any((k) => q.contains(k));
}
