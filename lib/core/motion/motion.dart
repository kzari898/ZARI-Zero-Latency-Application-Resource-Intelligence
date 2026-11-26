// ============================================================
//  core/motion/motion.dart
//  One motion system for the whole app (taste-skill motion.md,
//  translated to Flutter). Motion only answers something that
//  happened: navigation, a value or state changing, the pointer.
//  Under Windows "Animation effects" off (disableAnimations)
//  everything shows its final state at once.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

class Motion {
  Motion._();

  static const hoverIn = Duration(milliseconds: 150);
  static const hoverOut = Duration(milliseconds: 120);
  static const press = Duration(milliseconds: 90);
  static const panel = Duration(milliseconds: 200);
  static const slide = Duration(milliseconds: 240);
  static const enter = Duration(milliseconds: 520);
  static const stagger = Duration(milliseconds: 60);
  static const chart = Duration(milliseconds: 600);
  static const count = Duration(milliseconds: 1000);
  static const loop = Duration(milliseconds: 3200);
  /// A live value that updates every few seconds (chart, gauge, bar, number).
  static const live = Duration(milliseconds: 350);

  /// UI steps (hover, press, panels).
  static const ease = Cubic(.2, .8, .2, 1);

  /// Things arriving (entrances, a new value rolling in).
  static const enterCurve = Cubic(.22, 1, .36, 1);

  /// Something travelling from A to B (an indicator, a pulse).
  static const travel = Cubic(.65, 0, .35, 1);

  /// Windows "Animation effects" off, or ZARI not the focused window: then
  /// values update at rest. Every animation frame repaints the window
  /// (measured: idle dashboard 1.9% of a core still, ~28% animating), so
  /// motion only plays while someone is looking at it.
  static bool reduced(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || !inFront;

  static bool get inFront {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  /// [d], or zero under reduced motion.
  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}

/// Fades in and rises 8 px once per session for a given [id] (a screen's
/// first open). Siblings with the same id built in the same frame stagger
/// by [index]; later rebuilds and revisits show the content at rest.
class Entrance extends StatefulWidget {
  final String id;
  final int index;

  /// How far it rises (px). Wrap in a ClipRect with a larger value for a
  /// line rising out of a mask.
  final double rise;
  final Widget child;
  const Entrance({
    super.key,
    required this.id,
    this.index = 0,
    this.rise = 8,
    required this.child,
  });

  static final Set<String> _played = <String>{};

  @visibleForTesting
  static void resetSession() => _played.clear();

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.enter,
    value: 1,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Motion.enterCurve,
  );
  bool _decided = false;
  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    if (Motion.reduced(context) || Entrance._played.contains(widget.id)) return;
    _c.value = 0;
    // Marked after this frame, so every sibling built now still plays.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Entrance._played.add(widget.id),
    );
    _delay = Timer(Motion.stagger * widget.index.clamp(0, 12), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    child: widget.child,
    builder: (_, child) => Opacity(
      opacity: _t.value,
      child: Transform.translate(
        offset: Offset(0, (1 - _t.value) * widget.rise),
        child: child,
      ),
    ),
  );
}

/// A number that counts to its new value instead of jumping. [text] is the
/// value as the caller formats it ("1,234", "61.5", "87%"); the animation
/// keeps that shape (decimals, separators, prefix and suffix). Text that is
/// not a number ("—", "N/A") is shown as is.
class AnimatedNumber extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final Duration duration;
  const AnimatedNumber(
    this.text, {
    super.key,
    this.style,
    this.duration = Motion.count,
  });

  static final RegExp _num = RegExp(r'^(\D*?)(-?\d[\d,]*)(\.\d+)?(.*)$');

  /// [value] written in the same shape as [template] (unit-tested).
  static String formatLike(String template, double value) {
    final m = _num.firstMatch(template);
    if (m == null) return template;
    final decimals = (m.group(3)?.length ?? 1) - 1;
    final grouped = m.group(2)!.contains(',');
    var s = value.toStringAsFixed(decimals);
    if (grouped) {
      final parts = s.split('.');
      final neg = parts[0].startsWith('-');
      final digits = neg ? parts[0].substring(1) : parts[0];
      final withCommas = digits.replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
      s = '${neg ? '-' : ''}$withCommas${parts.length > 1 ? '.${parts[1]}' : ''}';
    }
    return '${m.group(1)}$s${m.group(4)}';
  }

  static double? parse(String text) {
    final m = _num.firstMatch(text);
    if (m == null) return null;
    return double.tryParse(
      '${m.group(2)!.replaceAll(',', '')}${m.group(3) ?? ''}',
    );
  }

  /// Later changes (a live value updating every few seconds) glide this fast.
  static const update = Motion.live;

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber> {
  bool _counted = false; // the count-up from zero plays once; updates are short

  @override
  Widget build(BuildContext context) {
    // Tabular figures so a counting number keeps its width (scoped here: Inter's tnum also widens '-' and '.').
    final text = widget.text, style = (widget.style ?? const TextStyle()).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final v = AnimatedNumber.parse(text);
    if (v == null || Motion.reduced(context)) return Text(text, style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: v),
      duration: _counted ? AnimatedNumber.update : widget.duration,
      curve: Motion.enterCurve,
      onEnd: () => _counted = true,
      builder: (_, x, __) =>
          Text(x == v ? text : AnimatedNumber.formatLike(text, x), style: style),
    );
  }
}

/// Loading placeholder shaped like the content it stands for (calm shimmer;
/// a flat block under reduced motion).
class Skeleton extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1A1E25) : const Color(0xFFE9ECF1);
    final block = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    if (Motion.reduced(context)) return block;
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: dark ? const Color(0xFF222222) : const Color(0xFFF6F7F9),
      period: const Duration(milliseconds: 1600),
      child: block,
    );
  }
}

/// Opens a message (an error, a notice) with a short slide and fade instead of
/// popping it in, and closes it the same way. [child] needs a key that changes
/// with its content (e.g. `ValueKey(errorText)`); null shows nothing.
class Reveal extends StatelessWidget {
  final Widget? child;
  const Reveal({super.key, this.child});

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: Motion.of(context, Motion.panel),
        curve: Motion.ease,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: Motion.of(context, Motion.panel),
          switchInCurve: Motion.enterCurve,
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, -0.15), end: Offset.zero).animate(a),
              child: c,
            ),
          ),
          child: child ?? const SizedBox(key: ValueKey('reveal-none'), width: double.infinity),
        ),
      );
}
