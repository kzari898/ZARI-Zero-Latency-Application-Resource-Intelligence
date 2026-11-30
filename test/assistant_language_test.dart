import 'package:flutter_test/flutter_test.dart';
import 'package:zari/models/chat_intent.dart';
import 'package:zari/services/chatbot/chat_intent_service.dart';

void main() {
  ChatIntentType type(String q) => ChatIntentService.parse(q).type;

  test('same question in other words and languages lands on the same topic', () {
    const cases = {
      ChatIntentType.modelStatus: [
        'how accurate is zari?', 'is the model any good, what is its accuracy', 'zari ki accuracy kitni hai',
        'model kitna sahi hai', 'زاری کی درستگی کتنی ہے', 'मॉडल कितना सटीक है',
      ],
      ChatIntentType.nextApp: ['which app will I open next?', 'agla app kaun sa hoga', 'اگلی ایپ کون سی ہے'],
      ChatIntentType.preloadStatus: ['what is preloaded right now?', 'abhi kya preload hai', 'which apps are warm in ram'],
      ChatIntentType.systemStatus: ['my laptop feels slow', 'pc kaisa chal raha hai', 'battery kitni hai', 'cpu garam hai kya'],
      ChatIntentType.notifications: ['when do notifications come?', 'notification kab aati hai', 'too many alerts'],
      ChatIntentType.zombies: ['any frozen apps?', 'koi app atka hua hai'],
      ChatIntentType.greeting: ['hello', 'assalam o alaikum', 'kaise ho'],
      ChatIntentType.thanks: ['thanks!', 'shukriya'],
      ChatIntentType.help: ['what can you do?', 'tum kya kar sakte ho', 'help'],
      ChatIntentType.preloadRule: ['what is the preload threshold?', 'how many apps does it preload'],
    };
    cases.forEach((expected, questions) {
      for (final q in questions) {
        expect(type(q), expected, reason: q);
      }
    });
  });

  test('commands work in Roman Urdu', () {
    expect(type('green mode on karo'), ChatIntentType.greenModeEnable);
    expect(type('green mode band karo'), ChatIntentType.greenModeDisable);
    final open = ChatIntentService.parse('spotify kholo');
    expect(open.type, ChatIntentType.openApp);
    expect(open.appName, 'Spotify');
    expect(type('edge kyun predict kiya'), ChatIntentType.predictionExplanation);
    expect(type('chrome preload kyun nahi hua'), ChatIntentType.safetyExplanation);
  });

  test('reply language follows the question', () {
    expect(ChatIntentService.detectLanguage('How accurate is ZARI?'), ChatLang.english);
    expect(ChatIntentService.detectLanguage('zari ki accuracy kitni hai'), ChatLang.roman);
    expect(ChatIntentService.detectLanguage('زاری کی درستگی کتنی ہے'), ChatLang.urdu);
    expect(ChatIntentService.detectLanguage('मॉडल कितना सटीक है'), ChatLang.roman);
  });
}
