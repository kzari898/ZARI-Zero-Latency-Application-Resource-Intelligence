// ============================================================
//  screens/chatbot/chatbot_screen.dart
//  ZARI Intelligence – Context-Aware AI System Assistant.
//  Natural language interface for predictions, system status,
//  Green Mode, Prediction Scheduler, Safety Guard, and Model Learning.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../models/chat_intent.dart';
import '../../services/chatbot/chatbot_service.dart';
import '../../widgets/glass_card.dart';
import '../../core/motion/motion.dart';

class ChatbotScreen extends ConsumerStatefulWidget {
  const ChatbotScreen({super.key});

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _send(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    _inputCtrl.clear();
    ref.read(chatbotServiceProvider.notifier).sendMessage(q);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final chatState = ref.watch(chatbotServiceProvider);

    // Auto-scroll when new messages arrive
    ref.listen(chatbotServiceProvider, (_, __) => _scrollToBottom());

    return Entrance(
      id: 'chatbot',
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: GlassConstants.cyanGradient,
                    borderRadius: GlassConstants.smallRadius,
                    boxShadow: GlassConstants.accentShadow,
                  ),
                  child: const Icon(
                    Icons.smart_toy_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ZARI INTELLIGENCE',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        letterSpacing: 4,
                        fontSize: 21,
                      ),
                    ),
                    Text(
                      'Context-aware AI assistant',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
                const Spacer(),

                // Status Indicator
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: GlassConstants.neonGreen.withValues(alpha: 0.12),
                    borderRadius: GlassConstants.pillRadius,
                    border: Border.all(
                      color: GlassConstants.neonGreen.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: GlassConstants.neonGreen,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: GlassConstants.neonGreen.withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ONLINE',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: GlassConstants.neonGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),

                // Reset / Clear Chat Button
                Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF171B21) : Colors.white.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? const Color(0xFF262B33) : GlassConstants.borderMedium,
                    ),
                  ),
                  child: IconButton(
                    tooltip: 'Reset Conversation',
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 19,
                      color: isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted,
                    ),
                    onPressed: () => ref.read(chatbotServiceProvider.notifier).clearHistory(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ── Main Chat Area ──────────────────────────────────
            Expanded(
              child: GlassCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                        itemCount: chatState.messages.length + (chatState.isTyping ? 1 : 0),
                        itemBuilder: (ctx, i) {
                          if (i == chatState.messages.length) {
                            return _TypingIndicator(isDark: isDark);
                          }
                          final bubble = _MessageBubble(
                            message: chatState.messages[i],
                            isDark: isDark,
                          );
                          // A new message rises in once; older ones (reached by scrolling) rest.
                          return i >= chatState.messages.length - 6
                              ? Entrance(id: 'msg:${chatState.messages[i].id}', rise: 14, child: bubble)
                              : bubble;
                        },
                      ),
                    ),
                    _InputBar(
                      controller: _inputCtrl,
                      isDark: isDark,
                      isTyping: chatState.isTyping,
                      onSend: _send,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Message Bubble ────────────────────────────────────────────
class _MessageBubble extends StatefulWidget {
  final ChatMessage message;
  final bool isDark;
  const _MessageBubble({required this.message, required this.isDark});

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  bool _hovered = false;
  bool _copied = false;

  void _copyToClipboard(BuildContext context) {
    Clipboard.setData(ClipboardData(text: widget.message.text));
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Copied to clipboard',
          style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12),
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF171B21),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: GlassConstants.neonCyan, width: 0.8),
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isUser = widget.message.isUser;
    final isDark = widget.isDark;
    final cardData = widget.message.cardData;
    final action = widget.message.confirmationAction;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(
          mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser) ...[
              const _Avatar(isUser: false),
              const SizedBox(width: 12),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment:
                    isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    decoration: BoxDecoration(
                      gradient: isUser ? GlassConstants.cyanGradient : null,
                      color: isUser
                          ? null
                          : (isDark
                              ? const Color(0xFF16182E).withValues(alpha: 0.95)
                              : GlassConstants.violetFill),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(18),
                        topRight: const Radius.circular(18),
                        bottomLeft: Radius.circular(isUser ? 18 : 4),
                        bottomRight: Radius.circular(isUser ? 4 : 18),
                      ),
                      border: isUser
                          ? null
                          : Border.all(
                              color: isDark
                                  ? const Color(0xFF262B33)
                                  : GlassConstants.borderMedium,
                              width: 1,
                            ),
                      boxShadow: [
                        if (isUser)
                          BoxShadow(
                            color: GlassConstants.neonCyan.withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          )
                        else
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _RichContent(
                          text: widget.message.text,
                          isUser: isUser,
                          isDark: isDark,
                        ),

                        // Embedded Result Cards
                        if (cardData != null) ...[
                          const SizedBox(height: 14),
                          _buildCard(cardData, isDark),
                        ],

                        // Interactive Confirmation Card
                        if (action != null) ...[
                          const SizedBox(height: 14),
                          _ConfirmationCard(action: action, isDark: isDark),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Message footer with timestamp and copy button
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${widget.message.timestamp.hour.toString().padLeft(2, '0')}:${widget.message.timestamp.minute.toString().padLeft(2, '0')}',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10,
                          color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted,
                        ),
                      ),
                      if (!isUser && _hovered) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _copyToClipboard(context),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _copied ? Icons.check_rounded : Icons.copy_rounded,
                                  size: 11,
                                  color: _copied
                                      ? GlassConstants.neonGreen
                                      : (isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  _copied ? 'Copied' : 'Copy',
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 9.5,
                                    color: _copied
                                        ? GlassConstants.neonGreen
                                        : (isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (isUser) ...[
              const SizedBox(width: 12),
              const _Avatar(isUser: true),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCard(ChatCardData cardData, bool isDark) {
    switch (cardData.type) {
      case CardType.predictionExplanation:
        return _PredictionExplanationCard(data: cardData.data, isDark: isDark);
      case CardType.systemStatus:
        return _SystemStatusCard(data: cardData.data, isDark: isDark);
      case CardType.predictionHistory:
        return _PredictionHistoryCard(data: cardData.data, isDark: isDark);
      case CardType.modelStatus:
        return _ModelStatusCard(data: cardData.data, isDark: isDark);
      case CardType.scheduleList:
        return _ScheduleListCard(data: cardData.data, isDark: isDark);
      case CardType.confirmation:
        return const SizedBox.shrink();
    }
  }
}

// ── Interactive Cards ─────────────────────────────────────────

class _ConfirmationCard extends ConsumerWidget {
  final ConfirmationAction action;
  final bool isDark;
  const _ConfirmationCard({required this.action, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (action.isExecuted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: GlassConstants.neonGreen.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.4)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 16, color: GlassConstants.neonGreen),
            SizedBox(width: 8),
            Text(
              'Action Confirmed & Executed',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: GlassConstants.neonGreen,
              ),
            ),
          ],
        ),
      );
    }

    if (action.isCancelled) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cancel_outlined, size: 16, color: isDark ? Colors.white60 : Colors.black54),
            const SizedBox(width: 8),
            Text(
              'Action Cancelled',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1014) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.5), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: GlassConstants.neonCyan.withValues(alpha: 0.15),
            blurRadius: 12,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.touch_app_rounded, color: GlassConstants.neonCyan, size: 18),
              const SizedBox(width: 8),
              Text(
                action.title.toUpperCase(),
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: GlassConstants.neonCyan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            action.description,
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? const Color(0xFFD4D8F5) : GlassConstants.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () {
                  ref.read(chatbotServiceProvider.notifier).cancelConfirmation(action);
                },
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: GlassConstants.neonCyan,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: GlassConstants.pillRadius),
                ),
                onPressed: () {
                  ref.read(chatbotServiceProvider.notifier).executeConfirmation(action);
                },
                child: const Text(
                  'Confirm Action',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PredictionExplanationCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isDark;
  const _PredictionExplanationCard({required this.data, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final appName = data['appName'] as String? ?? 'App';
    final confidence = (data['confidence'] as num?)?.toDouble() ?? 85.0;
    final time = data['time'] as String? ?? '';
    final day = data['day'] as String? ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1014) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GlassConstants.neonViolet.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: GlassConstants.neonViolet, size: 16),
              const SizedBox(width: 6),
              Text(
                '✦ LATEST PREDICTION ANALYSIS',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: GlassConstants.neonViolet,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: GlassConstants.neonGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Context Match: HIGH',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: GlassConstants.neonGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            appName,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _MetricChip(label: 'Confidence', value: '${confidence.toStringAsFixed(0)}%', isDark: isDark),
              const SizedBox(width: 8),
              _MetricChip(label: 'Time', value: time, isDark: isDark),
              const SizedBox(width: 8),
              _MetricChip(label: 'Day', value: day, isDark: isDark),
            ],
          ),
        ],
      ),
    );
  }
}

class _SystemStatusCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isDark;
  const _SystemStatusCard({required this.data, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1014) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.memory_rounded, color: GlassConstants.neonCyan, size: 16),
              const SizedBox(width: 6),
              const Text(
                'SYSTEM TELEMETRY SUMMARY',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: GlassConstants.neonCyan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetricChip(label: 'CPU Temp', value: data['cpuTemp'] ?? '47°C', isDark: isDark),
              _MetricChip(label: 'RAM Load', value: data['ramUsage'] ?? '62%', isDark: isDark),
              _MetricChip(label: 'Battery', value: data['battery'] ?? '73%', isDark: isDark),
              _MetricChip(label: 'Charging', value: data['charging'] ?? 'Yes', isDark: isDark),
              _MetricChip(label: 'Green Mode', value: data['greenMode'] ?? 'OFF', isDark: isDark),
              _MetricChip(label: 'Safety Guard', value: data['safetyGuard'] ?? 'NORMAL', isDark: isDark),
            ],
          ),
        ],
      ),
    );
  }
}

class _PredictionHistoryCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isDark;
  const _PredictionHistoryCard({required this.data, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final records = data['records'] as List<dynamic>? ?? [];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1014) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GlassConstants.borderMedium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RECENT PREDICTIONS',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: GlassConstants.neonCyan,
            ),
          ),
          const SizedBox(height: 10),
          ...records.take(5).map((r) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Text(
                      r['time'] ?? '',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                        color: isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        r['app'] ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                    Text(
                      r['confidence'] ?? '',
                      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      r['status'] ?? '',
                      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}

class _ModelStatusCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isDark;
  const _ModelStatusCard({required this.data, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1014) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GlassConstants.neonViolet.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology_rounded, color: GlassConstants.neonViolet, size: 16),
              const SizedBox(width: 6),
              Text(
                'MODEL SPECIFICATIONS',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: GlassConstants.neonViolet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetricChip(label: 'Format', value: data['format'] ?? 'TFLite', isDark: isDark),
              _MetricChip(label: 'Snapshots', value: '${data['records'] ?? 0}', isDark: isDark),
              _MetricChip(label: 'Accuracy', value: data['accuracy'] ?? 'Available', isDark: isDark),
              _MetricChip(label: 'Predictions', value: '${data['totalPredictions'] ?? 0}', isDark: isDark),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScheduleListCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isDark;
  const _ScheduleListCard({required this.data, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final schedules = data['schedules'] as List<dynamic>? ?? [];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1014) : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ACTIVE PREDICTION SCHEDULES',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: GlassConstants.neonCyan,
            ),
          ),
          const SizedBox(height: 10),
          ...schedules.map((s) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.schedule_rounded, size: 14, color: GlassConstants.neonCyan),
                    const SizedBox(width: 8),
                    Text(
                      s['day'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      s['timeRange'] ?? '',
                      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  final String label;
  final String value;
  final bool isDark;
  const _MetricChip({required this.label, required this.value, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171B21) : GlassConstants.violetFill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? const Color(0xFF262B33) : GlassConstants.borderMedium,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 10.5,
              color: isDark ? const Color(0xFFA3AAB5) : GlassConstants.textMuted,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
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
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        gradient: isUser ? GlassConstants.violetGradient : GlassConstants.cyanGradient,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: (isUser ? GlassConstants.neonViolet : GlassConstants.neonCyan)
                .withValues(alpha: 0.4),
            blurRadius: 8,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(
        isUser ? Icons.person_rounded : Icons.smart_toy_rounded,
        color: Colors.white,
        size: 17,
      ),
    );
  }
}

// ── Rich Content Renderer ─────────────────────────────────────
class _RichContent extends StatelessWidget {
  final String text;
  final bool isUser;
  final bool isDark;
  const _RichContent({
    required this.text,
    required this.isUser,
    required this.isDark,
  });

  static final _tableRowRx = RegExp(r'^\|(.+)\|$');
  static final _sepRowRx = RegExp(r'^\|[-| :]+\|$');

  @override
  Widget build(BuildContext context) {
    final baseColor = isUser
        ? Colors.white
        : (isDark ? const Color(0xFFE6E8EB) : GlassConstants.textPrimary);
    final lines = text.split('\n');

    final widgets = <Widget>[];
    int i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (_tableRowRx.hasMatch(line) &&
          i + 1 < lines.length &&
          _sepRowRx.hasMatch(lines[i + 1])) {
        final tableLines = <String>[];
        while (i < lines.length && _tableRowRx.hasMatch(lines[i])) {
          if (!_sepRowRx.hasMatch(lines[i])) tableLines.add(lines[i]);
          i++;
        }
        widgets.add(_TableBlock(
          rows: tableLines,
          isUser: isUser,
          isDark: isDark,
        ));
        widgets.add(const SizedBox(height: 8));
        continue;
      }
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );
  }
}

class _RichLine extends StatelessWidget {
  final String line;
  final Color baseColor;
  const _RichLine({required this.line, required this.baseColor});

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    final parts = line.split('**');
    for (int i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      spans.add(TextSpan(
        text: parts[i],
        style: TextStyle(
          fontWeight: i % 2 == 1 ? FontWeight.w700 : FontWeight.normal,
        ),
      ));
    }
    return Text.rich(
      TextSpan(
        children: spans,
        style: TextStyle(
          fontSize: 13.8,
          color: baseColor,
          height: 1.55,
        ),
      ),
    );
  }
}

class _TableBlock extends StatelessWidget {
  final List<String> rows;
  final bool isUser;
  final bool isDark;
  const _TableBlock({
    required this.rows,
    required this.isUser,
    required this.isDark,
  });

  List<String> _cells(String row) => row
      .split('|')
      .where((c) => c.isNotEmpty)
      .map((c) => c.trim())
      .toList();

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final header = _cells(rows.first);
    final body = rows.skip(1).map(_cells).toList();
    final accent = isUser ? Colors.white : GlassConstants.neonCyan;
    final borderC = isUser
        ? Colors.white.withValues(alpha: 0.3)
        : (isDark ? const Color(0xFF262B33) : GlassConstants.borderMedium);
    final evenBg = isUser
        ? Colors.white.withValues(alpha: 0.08)
        : (isDark
            ? const Color(0xFF12151A)
            : GlassConstants.violetFill.withValues(alpha: 0.4));

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        border: TableBorder.all(
          color: borderC,
          width: 0.8,
          borderRadius: BorderRadius.circular(8),
        ),
        defaultColumnWidth: const FlexColumnWidth(),
        children: [
          TableRow(
            decoration: BoxDecoration(
              color: isUser
                  ? Colors.white.withValues(alpha: 0.15)
                  : (isDark
                      ? GlassConstants.neonCyan.withValues(alpha: 0.15)
                      : GlassConstants.cyanFill),
            ),
            children: header
                .map((h) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Text(
                        h,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ))
                .toList(),
          ),
          ...body.asMap().entries.map((entry) {
            final even = entry.key % 2 == 0;
            return TableRow(
              decoration: BoxDecoration(
                color: even ? evenBg : Colors.transparent,
              ),
              children: entry.value
                  .map((cell) => Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          cell,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11,
                            color: isUser
                                ? Colors.white
                                : (isDark
                                    ? const Color(0xFFE6E8EB)
                                    : GlassConstants.textPrimary),
                          ),
                        ),
                      ))
                  .toList(),
            );
          }),
        ],
      ),
    );
  }
}

// ── Typing Indicator ──────────────────────────────────────────
class _TypingIndicator extends StatefulWidget {
  final bool isDark;
  const _TypingIndicator({required this.isDark});
  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          const _Avatar(isUser: false),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: widget.isDark
                  ? const Color(0xFF16182E).withValues(alpha: 0.95)
                  : GlassConstants.violetFill,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
              border: Border.all(
                color: widget.isDark
                    ? const Color(0xFF262B33)
                    : GlassConstants.borderMedium,
              ),
            ),
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) => Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  final t = (_ctrl.value + i * 0.3) % 1.0;
                  final scale = 0.6 + 0.4 * (t < 0.5 ? t * 2 : (1 - t) * 2);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: GlassConstants.neonCyan,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Input Bar ─────────────────────────────────────────────────
class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isDark;
  final bool isTyping;
  final ValueChanged<String> onSend;
  const _InputBar({
    required this.controller,
    required this.isDark,
    required this.isTyping,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              onSubmitted: isTyping ? null : onSend,
              style: TextStyle(
                fontSize: 14,
                color: isDark
                    ? const Color(0xFFE6E8EB)
                    : GlassConstants.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: 'Ask ZARI anything...',
                hintStyle: TextStyle(
                  color: isDark
                      ? const Color(0xFF8A929E)
                      : GlassConstants.textMuted,
                  fontSize: 13.5,
                ),
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF0B0D10)
                    : GlassConstants.inputBackground,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: GlassConstants.pillRadius,
                  borderSide: BorderSide(
                    color: isDark
                        ? const Color(0xFF262B33)
                        : GlassConstants.borderMedium,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: GlassConstants.pillRadius,
                  borderSide: BorderSide(
                    color: isDark
                        ? const Color(0xFF262B33)
                        : GlassConstants.borderMedium,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: GlassConstants.pillRadius,
                  borderSide: const BorderSide(
                    color: GlassConstants.neonCyan,
                    width: 1.8,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          _SendButton(
            isTyping: isTyping,
            onTap: isTyping ? () {} : () => onSend(controller.text),
          ),
        ],
      ),
    );
  }
}

class _SendButton extends StatefulWidget {
  final bool isTyping;
  final VoidCallback onTap;
  const _SendButton({required this.isTyping, required this.onTap});
  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.isTyping ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: widget.isTyping ? null : GlassConstants.cyanGradient,
            color: widget.isTyping ? Colors.grey.withValues(alpha: 0.3) : null,
            shape: BoxShape.circle,
            boxShadow: _hovered && !widget.isTyping
                ? [
                    BoxShadow(
                      color: GlassConstants.neonCyan.withValues(alpha: 0.45),
                      blurRadius: 14,
                      spreadRadius: 1,
                    )
                  ]
                : [],
          ),
          child: Icon(
            widget.isTyping ? Icons.hourglass_top_rounded : Icons.send_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }
}
