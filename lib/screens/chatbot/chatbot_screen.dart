// screens/chatbot/chatbot_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/glass_constants.dart';
import '../../widgets/glass_card.dart';

class _ChatMessage {
  final String text;
  final bool isUser;
  final DateTime time;
  _ChatMessage({required this.text, required this.isUser}) : time = DateTime.now();
}

class _ZariKB {
  static String respond(String input) {
    final q = input.toLowerCase().trim();
    if (_any(q, ['hi','hello','hey','greet','howdy'])) {
      return '👋 Hey! I\'m the **ZARI Assistant**. Ask me anything about how ZARI works!';
    }
    if (_any(q, ['what is zari','what does zari','explain zari','tell me about','about zari','describe'])) {
      return '🤖 **ZARI** stands for *Zero-latency Application Resource Intelligence*.\n\nIt\'s an AI-powered Windows desktop assistant that **predicts which app you\'ll open next** and pre-loads it before you click — removing cold-start delays.';
    }
    if (_any(q, ['location','office','university','uni','school','home','place','where','ssid'])) {
      return '📍 **Location Context**\n\nZARI uses your **WiFi SSID** to detect where you are. Each location has different app patterns, so the AI adapts:\n• 🏛️ University → lecture tools\n• 🏠 Home → entertainment apps\n• 💼 Office → productivity apps';
    }
    if (_any(q, ['bluetooth','bt','connected device','headphone'])) {
      return '📡 **Bluetooth Context**\n\nZARI monitors Bluetooth device count. Plugging in headphones often means you\'re about to open Spotify or YouTube — ZARI uses this as a prediction signal.';
    }
    if (_any(q, ['wifi','wi-fi','network','internet','signal'])) {
      return '📶 **WiFi Detection**\n\nZARI reads your WiFi SSID every few seconds. Combined with time-of-day and running apps, it builds a rich context for smarter predictions.';
    }
    if (_any(q, ['predict','prediction','how does it know','how does it work','machine learning','ml','model','ai','tflite','random forest'])) {
      return '🧠 **How ZARI Predicts**\n\nZARI collects a **12-feature vector** every few seconds:\n• Hour & day of week\n• WiFi SSID & signal\n• Bluetooth devices\n• Battery level & charging\n• CPU temperature\n• RAM usage %\n• Active app count\n\nA **TFLite Random Forest** runs on-device. Confidence > 85% triggers pre-loading.';
    }
    if (_any(q, ['ram','memory','clear ram','standby','manager'])) {
      return '💾 **RAM Manager**\n\nShows all running processes with memory & CPU usage:\n• 🔴 Spot **zombie processes**\n• 🧹 One-click **Clear Standby RAM**\n• 🔍 Filter by name, memory, CPU\n\nLike Task Manager — but smarter.';
    }
    if (_any(q, ['zombie','ghost','dead process','stuck','not responding'])) {
      return '🧟 **Zombie Processes**\n\nA zombie is an app that stopped responding but still consumes RAM. ZARI flags these automatically.\n\nTerminate them in one click from the RAM Manager or Zombie Detector screen.';
    }
    if (_any(q, ['green','energy','power','battery saving','eco','save power'])) {
      return '🌿 **Green Mode**\n\nReduces polling from every 3s → every 15s, saving ~80% prediction overhead.\n\n• Sidebar blobs turn green when active\n• State persists across restarts\n• Includes Eco Goals & achievement badges!';
    }
    if (_any(q, ['safety','temperature','temp','overheat','hot','protect','threshold'])) {
      return '🛡️ **Safety Protocol**\n\nZARI blocks AI pre-loading when:\n• CPU temp exceeds your **custom threshold** (default 40°C)\n• Battery drops below **20%**\n\nYou can adjust the temperature threshold using the slider in the Safety Monitor screen.';
    }
    if (_any(q, ['schedule','scheduler','time window','block','pause','quiet'])) {
      return '📅 **Prediction Scheduler**\n\nDefine time windows where ZARI pauses AI inference — study sessions, meetings, sleep hours.\n\nFeatures an **enchanting animated clock** with 4 styles: Analog, Digital Neon, Binary, Minimal.';
    }
    if (_any(q, ['log','history','record','track','data','behavioral'])) {
      return '📋 **Behavioral Logs**\n\nZARI records context snapshots in local SQLite. Logs are:\n• Synced to Firebase for model improvement\n• Viewable in the Logs screen with stats\n• Tied to your personal account only';
    }
    if (_any(q, ['different','unique','compare','vs','versus','task manager','better','other tools','special'])) {
      return '✨ **ZARI vs Others**\n\n| Feature | ZARI | Task Manager |\n|---|---|---|\n| AI prediction | ✅ | ❌ |\n| App pre-loading | ✅ | ❌ |\n| Location aware | ✅ | ❌ |\n| Zombie detection | ✅ | Basic |\n| Green Mode | ✅ | ❌ |\n| Safety protocol | ✅ | ❌ |';
    }
    if (_any(q, ['how to use','how do i','get started','setup','start','begin'])) {
      return '🚀 **Getting Started**\n\n1. **Sign in** with Google/email\n2. Grant **system permissions**\n3. Let ZARI run — it learns immediately\n4. Check **Dashboard** for live stats\n5. View **Inference** for predictions\n6. Use **RAM Manager** for memory\n7. Enable **Green Mode** on battery\n8. Set **Scheduler** for quiet hours';
    }
    if (_any(q, ['firebase','cloud','sync','firestore','online','realtime'])) {
      return '☁️ **Cloud Sync**\n\nBehavioral logs sync to **Firebase Firestore** every 15 minutes. All data is tied to your personal account and never shared.';
    }
    if (_any(q, ['inference','feature','vector','confidence'])) {
      return '🎯 **Inference Screen**\n\nShows the live 12-feature vector being fed into the TFLite model right now — battery, WiFi, time of day, etc.\n\nTop-5 predicted apps with confidence percentages. >85% triggers pre-loading.';
    }
    if (_any(q, ['profile','account','bio','avatar','photo'])) {
      return '👤 **Profile Screen**\n\nShows your account info, bio, and:\n• 📊 **ZARI Statistics** — logs recorded, schedules, account age\n• 💻 **System Info** — platform, AI model, data storage details';
    }
    if (_any(q, ['badge','achievement','goal','eco goal','reward'])) {
      return '🏆 **Eco Achievements**\n\nEarn badges in Green Mode:\n• 🌱 **Eco Starter** — first time enabling\n• ⚡ **Power Saver** — 1 hour total\n• 🌍 **Green Champion** — 10 hours total\n\nTrack your daily green goal and lifetime stats in the Green Mode screen!';
    }
    if (_any(q, ['clock','analog','digital','binary','minimal','style'])) {
      return '🕐 **Scheduler Clock**\n\nThe Scheduler has an enchanting animated clock with 4 styles:\n• **Analog** — glowing neon hands\n• **Digital Neon** — 7-segment glow\n• **Binary** — dot matrix columns\n• **Minimal** — clean flat design\n\nYour preference is saved automatically.';
    }
    // Smart fallback
    return '🤔 I\'m not sure about that. Try asking:\n• **What is ZARI?**\n• **How does the AI prediction work?**\n• **What are zombie processes?**\n• **How is ZARI different from Task Manager?**\n• **What is Green Mode?**\n• **Tell me about the Safety Protocol**\n• **How do I get started?**';
  }
  static bool _any(String q, List<String> kw) => kw.any((k) => q.contains(k));
}

const _suggestions = [
  'What is ZARI?','How does prediction work?','ZARI vs Task Manager',
  'What is Green Mode?','Zombie processes?','How to get started?',
];

class ChatbotScreen extends ConsumerStatefulWidget {
  const ChatbotScreen({super.key});
  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  final _inputCtrl  = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _isTyping = false;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500))..forward();
    _messages.add(_ChatMessage(
      text: '👋 Hi! I\'m the **ZARI Assistant**. Ask me anything about ZARI!\n\nWhat would you like to know?',
      isUser: false,
    ));
  }

  @override
  void dispose() { _fadeCtrl.dispose(); _inputCtrl.dispose(); _scrollCtrl.dispose(); super.dispose(); }

  void _send(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    _inputCtrl.clear();
    setState(() { _messages.add(_ChatMessage(text: q, isUser: true)); _isTyping = true; });
    _scrollToBottom();
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      setState(() { _messages.add(_ChatMessage(text: _ZariKB.respond(q), isUser: false)); _isTyping = false; });
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return FadeTransition(
      opacity: CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(gradient: GlassConstants.cyanGradient, borderRadius: GlassConstants.smallRadius, boxShadow: GlassConstants.accentShadow),
              child: const Icon(Icons.smart_toy_rounded, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ZARI ASSISTANT', style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5, fontSize: 22)),
              Text('Ask me anything about ZARI', style: theme.textTheme.bodyMedium),
            ]),
            const Spacer(),
            Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: GlassConstants.neonGreen, shape: BoxShape.circle, boxShadow: [BoxShadow(color: GlassConstants.neonGreen.withValues(alpha: 0.6), blurRadius: 6)])),
              const SizedBox(width: 6),
              Text('ONLINE', style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: GlassConstants.neonGreen)),
            ]),
          ]),
          const SizedBox(height: 20),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _SuggestionChip(label: _suggestions[i], isDark: isDark, onTap: () => _send(_suggestions[i])),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GlassCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                Expanded(
                  child: ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    itemCount: _messages.length + (_isTyping ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == _messages.length) return _TypingIndicator(isDark: isDark);
                      return _MessageBubble(message: _messages[i], isDark: isDark);
                    },
                  ),
                ),
                _InputBar(controller: _inputCtrl, isDark: isDark, onSend: _send),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Suggestion chip ───────────────────────────────────────────
class _SuggestionChip extends StatefulWidget {
  final String label; final bool isDark; final VoidCallback onTap;
  const _SuggestionChip({required this.label, required this.isDark, required this.onTap});
  @override State<_SuggestionChip> createState() => _SuggestionChipState();
}
class _SuggestionChipState extends State<_SuggestionChip> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered ? GlassConstants.neonViolet.withValues(alpha: 0.12) : (widget.isDark ? const Color(0xFF1C1F3A) : GlassConstants.violetFill),
            borderRadius: GlassConstants.pillRadius,
            border: Border.all(color: _hovered ? GlassConstants.neonViolet : (widget.isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium)),
          ),
          child: Text(widget.label, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: _hovered ? GlassConstants.neonViolet : (widget.isDark ? const Color(0xFF9B9FCC) : GlassConstants.textMuted))),
        ),
      ),
    );
  }
}

// ── Message bubble ────────────────────────────────────────────
class _MessageBubble extends StatelessWidget {
  final _ChatMessage message; final bool isDark;
  const _MessageBubble({required this.message, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[_Avatar(isUser: false), const SizedBox(width: 10)],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: isUser ? GlassConstants.cyanGradient : null,
                color: isUser ? null : (isDark ? const Color(0xFF1C1F3A) : GlassConstants.violetFill),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16), topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
                border: isUser ? null : Border.all(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium),
              ),
              child: _RichContent(text: message.text, isUser: isUser, isDark: isDark),
            ),
          ),
          if (isUser) ...[const SizedBox(width: 10), _Avatar(isUser: true)],
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final bool isUser;
  const _Avatar({required this.isUser});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32, height: 32,
      decoration: BoxDecoration(gradient: isUser ? GlassConstants.violetGradient : GlassConstants.cyanGradient, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(isUser ? Icons.person_rounded : Icons.smart_toy_rounded, color: Colors.white, size: 16),
    );
  }
}

// ── Rich content renderer (tables + bold + bullets) ───────────
class _RichContent extends StatelessWidget {
  final String text; final bool isUser; final bool isDark;
  const _RichContent({required this.text, required this.isUser, required this.isDark});

  static final _tableRowRx = RegExp(r'^\|(.+)\|$');
  static final _sepRowRx   = RegExp(r'^\|[-| :]+\|$');

  @override
  Widget build(BuildContext context) {
    final baseColor = isUser ? Colors.white : (isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary);
    final lines = text.split('\n');

    final widgets = <Widget>[];
    int i = 0;
    while (i < lines.length) {
      final line = lines[i];
      // Detect table block
      if (_tableRowRx.hasMatch(line) && i + 1 < lines.length && _sepRowRx.hasMatch(lines[i + 1])) {
        final tableLines = <String>[];
        while (i < lines.length && _tableRowRx.hasMatch(lines[i])) {
          if (!_sepRowRx.hasMatch(lines[i])) tableLines.add(lines[i]);
          i++;
        }
        widgets.add(_TableBlock(rows: tableLines, isUser: isUser, isDark: isDark));
        widgets.add(const SizedBox(height: 8));
        continue;
      }
      // Normal line
      if (line.isNotEmpty) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _RichLine(line: line, baseColor: baseColor),
        ));
      } else {
        widgets.add(const SizedBox(height: 4));
      }
      i++;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: widgets);
  }
}

class _RichLine extends StatelessWidget {
  final String line; final Color baseColor;
  const _RichLine({required this.line, required this.baseColor});

  @override
  Widget build(BuildContext context) {
    // Build inline spans handling **bold**
    final spans = <TextSpan>[];
    final parts = line.split('**');
    for (int i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      spans.add(TextSpan(
        text: parts[i],
        style: TextStyle(fontWeight: i % 2 == 1 ? FontWeight.w700 : FontWeight.normal),
      ));
    }
    return Text.rich(
      TextSpan(children: spans, style: TextStyle(fontSize: 13.5, color: baseColor, height: 1.55)),
    );
  }
}

class _TableBlock extends StatelessWidget {
  final List<String> rows; final bool isUser; final bool isDark;
  const _TableBlock({required this.rows, required this.isUser, required this.isDark});

  List<String> _cells(String row) =>
      row.split('|').where((c) => c.isNotEmpty).map((c) => c.trim()).toList();

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final header = _cells(rows.first);
    final body   = rows.skip(1).map(_cells).toList();
    final accent = isUser ? Colors.white : GlassConstants.neonCyan;
    final borderC = isUser ? Colors.white.withValues(alpha: 0.3) : (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium);
    final evenBg  = isUser ? Colors.white.withValues(alpha: 0.08) : (isDark ? const Color(0xFF14162A) : GlassConstants.violetFill.withValues(alpha: 0.4));

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        border: TableBorder.all(color: borderC, width: 0.8, borderRadius: BorderRadius.circular(8)),
        defaultColumnWidth: const FlexColumnWidth(),
        children: [
          // Header row
          TableRow(
            decoration: BoxDecoration(color: isUser ? Colors.white.withValues(alpha: 0.15) : (isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill)),
            children: header.map((h) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Text(h, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, fontWeight: FontWeight.w700, color: accent)),
            )).toList(),
          ),
          // Body rows
          ...body.asMap().entries.map((entry) {
            final even = entry.key % 2 == 0;
            return TableRow(
              decoration: BoxDecoration(color: even ? evenBg : Colors.transparent),
              children: entry.value.map((cell) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(cell, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: isUser ? Colors.white : (isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary))),
              )).toList(),
            );
          }),
        ],
      ),
    );
  }
}

// ── Typing indicator ──────────────────────────────────────────
class _TypingIndicator extends StatefulWidget {
  final bool isDark;
  const _TypingIndicator({required this.isDark});
  @override State<_TypingIndicator> createState() => _TypingIndicatorState();
}
class _TypingIndicatorState extends State<_TypingIndicator> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  @override void initState() { super.initState(); _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(); }
  @override void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(children: [
        _Avatar(isUser: false), const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1C1F3A) : GlassConstants.violetFill,
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16), bottomRight: Radius.circular(16), bottomLeft: Radius.circular(4)),
            border: Border.all(color: widget.isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium),
          ),
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, __) => Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (i) {
                final t = (_ctrl.value + i * 0.3) % 1.0;
                final scale = 0.6 + 0.4 * (t < 0.5 ? t * 2 : (1 - t) * 2);
                return Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Transform.scale(scale: scale, child: Container(width: 7, height: 7, decoration: BoxDecoration(color: GlassConstants.neonViolet, shape: BoxShape.circle))));
              }),
            ),
          ),
        ),
      ]),
    );
  }
}

// ── Input bar ─────────────────────────────────────────────────
class _InputBar extends StatelessWidget {
  final TextEditingController controller; final bool isDark; final ValueChanged<String> onSend;
  const _InputBar({required this.controller, required this.isDark, required this.onSend});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak))),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: controller,
            onSubmitted: onSend,
            style: TextStyle(fontSize: 14, color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary),
            decoration: InputDecoration(
              hintText: 'Ask me about ZARI...',
              hintStyle: TextStyle(color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
              filled: true,
              fillColor: isDark ? const Color(0xFF0D0E1A) : GlassConstants.inputBackground,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(borderRadius: GlassConstants.pillRadius, borderSide: BorderSide(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium)),
              enabledBorder: OutlineInputBorder(borderRadius: GlassConstants.pillRadius, borderSide: BorderSide(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium)),
              focusedBorder: OutlineInputBorder(borderRadius: GlassConstants.pillRadius, borderSide: const BorderSide(color: GlassConstants.neonViolet, width: 2)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        _SendButton(onTap: () => onSend(controller.text)),
      ]),
    );
  }
}

class _SendButton extends StatefulWidget {
  final VoidCallback onTap;
  const _SendButton({required this.onTap});
  @override State<_SendButton> createState() => _SendButtonState();
}
class _SendButtonState extends State<_SendButton> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 46, height: 46,
          decoration: BoxDecoration(gradient: GlassConstants.cyanGradient, shape: BoxShape.circle, boxShadow: _hovered ? GlassConstants.accentShadow : []),
          child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}
