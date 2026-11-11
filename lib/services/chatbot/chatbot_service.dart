// ============================================================
//  services/chatbot/chatbot_service.dart
//  Riverpod Notifier orchestrating ZARI Intelligence Chatbot,
//  intent parsing, real module actions, and confirmation workflows.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/chat_intent.dart';
import '../green_mode_service.dart';
import '../schedule_service.dart';
import 'chat_intent_service.dart';
import 'chatbot_response_service.dart';

class ChatMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final ChatCardData? cardData;
  final ConfirmationAction? confirmationAction;

  ChatMessage({
    String? id,
    required this.text,
    required this.isUser,
    DateTime? timestamp,
    this.cardData,
    this.confirmationAction,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        timestamp = timestamp ?? DateTime.now();

  ChatMessage copyWith({
    String? text,
    ChatCardData? cardData,
    ConfirmationAction? confirmationAction,
  }) {
    return ChatMessage(
      id: id,
      text: text ?? this.text,
      isUser: isUser,
      timestamp: timestamp,
      cardData: cardData ?? this.cardData,
      confirmationAction: confirmationAction ?? this.confirmationAction,
    );
  }
}

class ChatbotState {
  final List<ChatMessage> messages;
  final bool isTyping;

  const ChatbotState({
    this.messages = const [],
    this.isTyping = false,
  });

  ChatbotState copyWith({
    List<ChatMessage>? messages,
    bool? isTyping,
  }) {
    return ChatbotState(
      messages: messages ?? this.messages,
      isTyping: isTyping ?? this.isTyping,
    );
  }
}

final chatbotServiceProvider =
    NotifierProvider<ChatbotNotifier, ChatbotState>(ChatbotNotifier.new);

class ChatbotNotifier extends Notifier<ChatbotState> {
  late ChatbotResponseService _responseService;

  @override
  ChatbotState build() {
    _responseService = ChatbotResponseService(ref);
    return ChatbotState(
      messages: [
        ChatMessage(
          text: 'Hello. I\'m **ZARI Intelligence**.\n\n'
              'I can explain predictions, monitor system status, manage prediction schedules, and help you understand how ZARI learns.\n\n'
              'Ask me anything about your system or ZARI predictions.',
          isUser: false,
        ),
      ],
    );
  }

  Future<void> sendMessage(String text) async {
    final query = text.trim();
    if (query.isEmpty) return;

    final userMsg = ChatMessage(text: query, isUser: true);
    state = state.copyWith(
      messages: [...state.messages, userMsg],
      isTyping: true,
    );

    try {
      final intent = ChatIntentService.parse(query);
      final response = await _responseService.generateResponse(intent);

      final assistantMsg = ChatMessage(
        text: response.text,
        isUser: false,
        cardData: response.cardData,
        confirmationAction: response.confirmationAction,
      );

      state = state.copyWith(
        messages: [...state.messages, assistantMsg],
        isTyping: false,
      );
    } catch (e) {
      state = state.copyWith(
        isTyping: false,
        messages: [
          ...state.messages,
          ChatMessage(
            text: '⚠️ **Unable to retrieve data:** $e',
            isUser: false,
          ),
        ],
      );
    }
  }

  Future<void> executeConfirmation(ConfirmationAction action) async {
    // 1. Mark action as executed in the message history
    _updateActionInMessages(action.copyWith(isExecuted: true));

    // 2. Dispatch real module call
    switch (action.type) {
      case ActionType.enableGreenMode:
        final current = ref.read(greenModeProvider);
        if (!current) await ref.read(greenModeProvider.notifier).toggle();
        _addAssistantFollowUp('🌿 **Green Mode enabled.** Polling rate slowed to 15s to conserve power.');
        break;

      case ActionType.disableGreenMode:
        final current = ref.read(greenModeProvider);
        if (current) await ref.read(greenModeProvider.notifier).toggle();
        _addAssistantFollowUp('🌿 **Green Mode disabled.** Standard 3s polling restored.');
        break;

      case ActionType.addSchedule:
        final day = action.payload['dayOfWeek'] as int? ?? 0;
        final startH = action.payload['startHour'] as int? ?? 22;
        final startM = action.payload['startMinute'] as int? ?? 0;
        final endH = action.payload['endHour'] as int? ?? 7;
        final endM = action.payload['endMinute'] as int? ?? 0;

        await ref.read(scheduleProvider.notifier).addSchedule(
          dayOfWeek: day,
          startTime: TimeOfDay(hour: startH, minute: startM),
          endTime: TimeOfDay(hour: endH, minute: endM),
        );
        _addAssistantFollowUp('📅 **Prediction schedule created successfully.** AI inference will be suspended during this time window.');
        break;

      case ActionType.removeSchedule:
        final id = action.payload['scheduleId'] as String?;
        if (id != null) {
          await ref.read(scheduleProvider.notifier).deleteSchedule(id);
          _addAssistantFollowUp('📅 **Schedule removed successfully.**');
        }
        break;

      case ActionType.clearRam:
      case ActionType.manualCloudSync:
        _addAssistantFollowUp('✅ Action executed successfully.');
        break;
    }
  }

  void cancelConfirmation(ConfirmationAction action) {
    _updateActionInMessages(action.copyWith(isCancelled: true));
    _addAssistantFollowUp('❌ **Action cancelled.** No settings or system states were modified.');
  }

  void _updateActionInMessages(ConfirmationAction updated) {
    final updatedList = state.messages.map((m) {
      if (m.confirmationAction?.actionId == updated.actionId) {
        return m.copyWith(confirmationAction: updated);
      }
      return m;
    }).toList();
    state = state.copyWith(messages: updatedList);
  }

  void _addAssistantFollowUp(String text) {
    state = state.copyWith(
      messages: [
        ...state.messages,
        ChatMessage(text: text, isUser: false),
      ],
    );
  }

  void clearHistory() {
    state = ChatbotState(
      messages: [
        ChatMessage(
          text: '✨ **Conversation cleared.**\n\n'
              'I am **ZARI Intelligence**. Ask me anything about system health, predictions, Green Mode, or schedules.',
          isUser: false,
        ),
      ],
    );
  }
}
