// ============================================================
//  models/chat_intent.dart
//  Data models for ZARI Intelligence Intent Classification,
//  Interactive Confirmation Actions, and Embedded Result Cards.
// ============================================================

import 'package:flutter/material.dart';

enum ChatIntentType {
  predictionExplanation,
  predictionHistory,
  predictionFeedback,
  modelStatus,
  systemStatus,
  safetyExplanation,
  greenModeStatus,
  greenModeEnable,
  greenModeDisable,
  schedulerView,
  schedulerAdd,
  schedulerRemove,
  settingsExplanation,
  zariHelp,
  nextApp,
  preloadStatus,
  preloadRule,
  notifications,
  zombies,
  openApp,
  greeting,
  thanks,
  help,
  generalQuestion,
}

/// Language the user wrote in; replies follow it.
enum ChatLang { english, roman, urdu }

/// Parsed result from user input
class ParsedIntent {
  final ChatIntentType type;
  final double confidence;
  final String rawText;
  final String? appName;
  final String? actualApp;
  final bool? isFeedbackCorrect;
  final int? dayOfWeek; // 1 (Mon) - 7 (Sun), or 0 for every day
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;
  final String? scheduleId;
  final String? settingKey;
  final ChatLang lang;

  const ParsedIntent({
    required this.type,
    this.confidence = 1.0,
    required this.rawText,
    this.appName,
    this.actualApp,
    this.isFeedbackCorrect,
    this.dayOfWeek,
    this.startTime,
    this.endTime,
    this.scheduleId,
    this.settingKey,
    this.lang = ChatLang.english,
  });
}

/// Types of system state actions requiring user confirmation
enum ActionType {
  enableGreenMode,
  disableGreenMode,
  addSchedule,
  removeSchedule,
}

/// Interactive confirmation payload shown in chat
class ConfirmationAction {
  final String actionId;
  final ActionType type;
  final String title;
  final String description;
  final Map<String, dynamic> payload;
  final bool isExecuted;
  final bool isCancelled;

  const ConfirmationAction({
    required this.actionId,
    required this.type,
    required this.title,
    required this.description,
    this.payload = const {},
    this.isExecuted = false,
    this.isCancelled = false,
  });

  ConfirmationAction copyWith({
    bool? isExecuted,
    bool? isCancelled,
  }) {
    return ConfirmationAction(
      actionId: actionId,
      type: type,
      title: title,
      description: description,
      payload: payload,
      isExecuted: isExecuted ?? this.isExecuted,
      isCancelled: isCancelled ?? this.isCancelled,
    );
  }
}

// ── Card Data Models for Chat Responses ───────────────────────

enum CardType {
  systemStatus,
  predictionExplanation,
  predictionHistory,
  modelStatus,
  scheduleList,
  confirmation,
}

class ChatCardData {
  final CardType type;
  final Map<String, dynamic> data;

  const ChatCardData({required this.type, required this.data});
}
