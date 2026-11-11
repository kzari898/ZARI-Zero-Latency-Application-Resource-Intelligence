// ============================================================
//  test/services/zari_intelligence_test.dart
//  Tests for ZARI Intelligence Chatbot intent classification,
//  natural language commands, and confirmation workflows.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zari/models/chat_intent.dart';
import 'package:zari/services/chatbot/chat_intent_service.dart';

void main() {
  group('ZARI Intelligence Intent Classification Tests', () {
    test('Classifies Prediction Explanation queries', () {
      final intent1 = ChatIntentService.parse('Why did you predict Edge?');
      expect(intent1.type, ChatIntentType.predictionExplanation);
      expect(intent1.appName, 'Edge');

      final intent2 = ChatIntentService.parse('Explain prediction');
      expect(intent2.type, ChatIntentType.predictionExplanation);
    });

    test('Classifies Prediction History queries', () {
      final intent = ChatIntentService.parse('What did you predict today?');
      expect(intent.type, ChatIntentType.predictionHistory);

      final intent2 = ChatIntentService.parse('Show my prediction history');
      expect(intent2.type, ChatIntentType.predictionHistory);
    });

    test('Classifies Prediction Feedback queries', () {
      final intentWrong = ChatIntentService.parse('The prediction was wrong, I actually opened VS Code');
      expect(intentWrong.type, ChatIntentType.predictionFeedback);
      expect(intentWrong.isFeedbackCorrect, false);
      expect(intentWrong.actualApp, 'VS Code');

      final intentCorrect = ChatIntentService.parse('That prediction was correct');
      expect(intentCorrect.type, ChatIntentType.predictionFeedback);
      expect(intentCorrect.isFeedbackCorrect, true);
    });

    test('Classifies System Status queries', () {
      final intent = ChatIntentService.parse('How is my computer doing?');
      expect(intent.type, ChatIntentType.systemStatus);

      final intentRam = ChatIntentService.parse('What is my RAM usage?');
      expect(intentRam.type, ChatIntentType.systemStatus);
    });

    test('Classifies Model Status queries', () {
      final intent = ChatIntentService.parse('How accurate is ZARI?');
      expect(intent.type, ChatIntentType.modelStatus);

      final intentTrained = ChatIntentService.parse('When was the model trained?');
      expect(intentTrained.type, ChatIntentType.modelStatus);
    });

    test('Classifies Green Mode controls', () {
      final intentOn = ChatIntentService.parse('Turn on Green Mode');
      expect(intentOn.type, ChatIntentType.greenModeEnable);

      final intentOff = ChatIntentService.parse('Turn off Green Mode');
      expect(intentOff.type, ChatIntentType.greenModeDisable);

      final intentStatus = ChatIntentService.parse('Is Green Mode active?');
      expect(intentStatus.type, ChatIntentType.greenModeStatus);
    });

    test('Classifies Scheduler Natural Language commands', () {
      final intentUntil = ChatIntentService.parse('Stop predictions until 5 PM');
      expect(intentUntil.type, ChatIntentType.schedulerAdd);
      expect(intentUntil.endTime, const TimeOfDay(hour: 17, minute: 0));

      final intentRange = ChatIntentService.parse('Stop predictions from 10 PM to 7 AM every day');
      expect(intentRange.type, ChatIntentType.schedulerAdd);
      expect(intentRange.startTime, const TimeOfDay(hour: 22, minute: 0));
      expect(intentRange.endTime, const TimeOfDay(hour: 7, minute: 0));
      expect(intentRange.dayOfWeek, 0);

      final intentView = ChatIntentService.parse('Show my prediction schedule');
      expect(intentView.type, ChatIntentType.schedulerView);
    });

    test('Classifies Safety Guard queries', () {
      final intent = ChatIntentService.parse('Why didn\'t you preload Chrome?');
      expect(intent.type, ChatIntentType.safetyExplanation);
      expect(intent.appName, 'Chrome');
    });

    test('Classifies ZARI Help queries', () {
      final intent = ChatIntentService.parse('What is ZARI?');
      expect(intent.type, ChatIntentType.zariHelp);
    });
  });
}
