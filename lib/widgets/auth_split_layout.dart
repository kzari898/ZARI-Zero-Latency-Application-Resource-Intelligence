// ============================================================
//  widgets/auth_split_layout.dart
//  The signed-out screens' shared frame (welcome, sign in, sign up,
//  forgot password): an inset dark brand card with the screen's
//  tagline and a preview of ZARI at work, beside the form. Sign in
//  puts the card on the right, sign up on the left; moving between
//  screens slides the card across and turns it over.
//  The card drops away on narrow windows.
// ============================================================

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/constants/glass_constants.dart';
import '../core/motion/motion.dart';

class AuthSplitLayout extends StatefulWidget {
  /// Panel tagline and its supporting line.
  final String headline;
  final String body;

  /// Top-right of the form side, e.g. "New to ZARI? Create account".
  final Widget? topAction;

  /// The form column (max 400 wide).
  final Widget child;

  /// Brand card on the right of the form (sign in) instead of the left.
  final bool panelOnRight;

  const AuthSplitLayout({
    super.key,
    required this.headline,
    required this.body,
    required this.child,
    this.topAction,
    this.panelOnRight = false,
  });

  /// The card the previous auth screen showed: side and face. A new screen
  /// whose card sits on the other side flips over from there.
  static ({bool onRight, String headline, String body})? _last;

  @visibleForTesting
  static void resetFlip() => _last = null;

  @override
  State<AuthSplitLayout> createState() => _AuthSplitLayoutState();
}

class _AuthSplitLayoutState extends State<AuthSplitLayout> with SingleTickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 760), value: 1);
  ({bool onRight, String headline, String body})? _from;
  bool _decided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    final last = AuthSplitLayout._last;
    if (last != null && last.onRight != widget.panelOnRight && !Motion.reduced(context)) {
      _from = last;
      _flip.forward(from: 0).whenComplete(() { if (mounted) setState(() => _from = null); });
    }
  }

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    AuthSplitLayout._last = (onRight: widget.panelOnRight, headline: widget.headline, body: widget.body);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 960;
          final form = Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 24, 32, 0),
                child: Row(children: [
                  if (!wide) const AuthLogo(),
                  const Spacer(),
                  if (widget.topAction != null) widget.topAction!,
                ]),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 32),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Entrance(id: 'auth-form', child: widget.child),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 13, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Text('Secured by Firebase Authentication', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          );
          if (!wide) return form;
          final w = box.maxWidth, panelW = w * 5 / 11, formW = w - panelW;
          final right = widget.panelOnRight;
          // The card starts where the previous screen had it, travels to its
          // own side and turns over on the way: old face, then this screen's.
          final card = AnimatedBuilder(
            animation: _flip,
            builder: (_, __) {
              final from = _from;
              final face = _BrandPanel(headline: widget.headline, body: widget.body);
              if (from == null) return face;
              final t = Motion.travel.transform(_flip.value);
              final front = t < 0.5;
              return KeyedSubtree(
                key: const ValueKey('auth-card-flip'),
                child: Transform.translate(
                  offset: Offset((right ? -formW : formW) * (1 - t), 0),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0011)
                      ..rotateY((front ? t : t - 1) * math.pi * (right ? 1 : -1)),
                    child: front ? _BrandPanel(headline: from.headline, body: from.body) : face,
                  ),
                ),
              );
            },
          );
          return Stack(children: [
            Positioned(top: 0, bottom: 0, left: right ? 0 : panelW, width: formW, child: form),
            Positioned(top: 0, bottom: 0, left: right ? formW : 0, width: panelW, child: card),
          ]);
        }),
      ),
    );
  }
}

/// Form title + one supporting line.
class AuthHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  const AuthHeader({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text(subtitle, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 32),
      ],
    );
  }
}

/// Label above a field (the field itself shows only a hint).
class AuthFieldLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const AuthFieldLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
          if (trailing != null) trailing!,
        ]),
      );
}

/// "Question? Action" link pair for the top-right corner.
class AuthSwitchLink extends StatelessWidget {
  final String question;
  final String action;
  final VoidCallback? onTap;
  const AuthSwitchLink({super.key, required this.question, required this.action, this.onTap});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(question, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(width: 4),
          TextButton(onPressed: onTap, child: Text(action)),
        ],
      );
}

class AuthLogo extends StatelessWidget {
  final bool onDark;
  const AuthLogo({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 34, height: 34,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF5B9BF0), GlassConstants.neonViolet],
          ),
          borderRadius: GlassConstants.smallRadius,
          boxShadow: [
            BoxShadow(color: GlassConstants.neonViolet.withValues(alpha: 0.45), blurRadius: 16, spreadRadius: -4, offset: const Offset(0, 6)),
          ],
        ),
        alignment: Alignment.center,
        child: const Text('Z', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
      ),
      const SizedBox(width: 10),
      Text('ZARI', style: TextStyle(
        fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 0.6,
        color: onDark ? Colors.white : Theme.of(context).colorScheme.onSurface,
      )),
    ]);
  }
}

// ── Left: the brand panel ─────────────────────────────────────
class _BrandPanel extends StatelessWidget {
  final String headline;
  final String body;
  const _BrandPanel({required this.headline, required this.body});

  static const _ink = Color(0xFF0A0E17);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: DecoratedBox(
          decoration: const BoxDecoration(color: _ink),
          child: Stack(children: [
            // Two static lights and a faint dot grid: depth without motion.
            const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.9, -1.0), radius: 1.1,
                colors: [Color(0x552B72E0), Color(0x002B72E0)],
              ),
            ))),
            const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(1.1, 1.0), radius: 0.9,
                colors: [Color(0x330EA5C6), Color(0x000EA5C6)],
              ),
            ))),
            const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _DotGrid()))),
            Padding(
              padding: const EdgeInsets.fromLTRB(44, 40, 44, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AuthLogo(onDark: true),
                  const Spacer(flex: 3),
                  Entrance(
                    id: 'auth-panel', rise: 16,
                    child: Text(headline, style: const TextStyle(
                      fontSize: 40, height: 1.08, fontWeight: FontWeight.w700,
                      letterSpacing: -1.4, color: Colors.white,
                    )),
                  ),
                  const SizedBox(height: 16),
                  Entrance(
                    id: 'auth-panel', index: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Text(body, style: TextStyle(
                        fontSize: 15.5, height: 1.55, color: Colors.white.withValues(alpha: 0.68),
                      )),
                    ),
                  ),
                  const SizedBox(height: 36),
                  const Entrance(id: 'auth-panel', index: 2, child: _PreviewCard()),
                  const Spacer(flex: 4),
                  const Wrap(spacing: 24, runSpacing: 10, children: [
                    _Trust(icon: Icons.memory_rounded, text: 'On-device model'),
                    _Trust(icon: Icons.thermostat_rounded, text: 'Pauses at 75 °C'),
                    _Trust(icon: Icons.bedtime_outlined, text: 'Quiet hours'),
                  ]),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Trust extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Trust({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = Colors.white.withValues(alpha: 0.6);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: c),
      const SizedBox(width: 7),
      Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: c)),
    ]);
  }
}

/// A glass card showing what ZARI does: an example next-app prediction,
/// swapped every 3.2 s (held still under reduced motion).
class _PreviewCard extends StatefulWidget {
  const _PreviewCard();
  @override
  State<_PreviewCard> createState() => _PreviewCardState();
}

class _PreviewCardState extends State<_PreviewCard> {
  static const _examples = [
    (Icons.code_rounded,         'Visual Studio Code', 97, 'Weekday mornings'),
    (Icons.public_rounded,       'Chrome',             91, 'After Outlook'),
    (Icons.music_note_rounded,   'Spotify',            88, 'Evenings on Wi-Fi'),
  ];
  Timer? _timer;
  int _i = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    _timer = Motion.reduced(context)
        ? null
        : Timer.periodic(Motion.loop, (_) => setState(() => _i = (_i + 1) % _examples.length));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (icon, name, pct, habit) = _examples[_i];
    final dim = Colors.white.withValues(alpha: 0.55);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text('NEXT UP', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, letterSpacing: 1.2, color: dim)),
              const Spacer(),
              Text('example', style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.35))),
            ]),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.slide),
              // The old example clears out fast so the two never read as one.
              reverseDuration: Motion.of(context, Motion.hoverOut),
              switchInCurve: Motion.enterCurve,
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a),
                  child: c,
                ),
              ),
              child: Row(
                key: ValueKey(name),
                children: [
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: Colors.white, size: 21),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
                      const SizedBox(height: 2),
                      Text('$pct% confidence · $habit', style: TextStyle(fontSize: 12.5, color: dim)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: GlassConstants.neonGreen.withValues(alpha: 0.16),
                      borderRadius: GlassConstants.pillRadius,
                    ),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.bolt_rounded, size: 13, color: Color(0xFF4ADE9F)),
                      SizedBox(width: 4),
                      Text('Preloaded', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF4ADE9F))),
                    ]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Confidence bar glides between examples.
            ClipRRect(
              borderRadius: GlassConstants.pillRadius,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: pct / 100),
                duration: Motion.of(context, Motion.chart),
                curve: Motion.ease,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v, minHeight: 5,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  valueColor: const AlwaysStoppedAnimation(Color(0xFF5B9BF0)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DotGrid extends CustomPainter {
  const _DotGrid();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.045);
    const step = 22.0;
    for (var x = step / 2; x < size.width; x += step) {
      for (var y = step / 2; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 0.9, p);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGrid oldDelegate) => false;
}
