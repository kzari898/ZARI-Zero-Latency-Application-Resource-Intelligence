// ============================================================
//  widgets/engine_pipeline_flow.dart
//  The dashboard's moment: the engine's pipeline as a row of
//  stages. Every time the engine writes a new status (every 3 s)
//  one pulse travels from the first stage to the last, lighting
//  each stage as it passes. Nothing moves while the engine is
//  stopped or under reduced motion.
// ============================================================

import 'package:flutter/material.dart';

import '../core/motion/motion.dart';

class PipelineStage {
  final IconData icon;
  final String label;
  final String detail;
  final Color color;
  const PipelineStage({required this.icon, required this.label, required this.detail, required this.color});
}

class EnginePipelineFlow extends StatefulWidget {
  /// Changes on every engine update (the status timestamp); each change sends one pulse.
  final Object? tick;
  final bool live;
  final List<PipelineStage> stages;
  const EnginePipelineFlow({super.key, required this.tick, required this.live, required this.stages});

  @override
  State<EnginePipelineFlow> createState() => _EnginePipelineFlowState();
}

class _EnginePipelineFlowState extends State<EnginePipelineFlow> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Motion.travel);

  @override
  void didUpdateWidget(EnginePipelineFlow old) {
    super.didUpdateWidget(old);
    if (widget.tick != old.tick && widget.live && !Motion.reduced(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final line = dark ? const Color(0xFF262B33) : const Color(0xFFDDE1E7);
    final muted = dark ? const Color(0xFF8A929E) : const Color(0xFF5F6672);
    final n = widget.stages.length - 1;

    // Its own layer: a pulse frame repaints this row only, not the card around it.
    return RepaintBoundary(child: AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final running = _c.isAnimating;
        final pos = _t.value * n; // 0 … n: where the pulse is
        return Row(
          children: [
            for (var i = 0; i <= n; i++) ...[
              Expanded(
                flex: 4,
                child: _Node(
                  stage: widget.stages[i],
                  // Lights up as the pulse arrives, fades as it moves on.
                  glow: running ? (1 - (pos - i).abs()).clamp(0.0, 1.0) : 0,
                  dim: !widget.live,
                  muted: muted,
                ),
              ),
              if (i < n)
                Expanded(
                  flex: 1,
                  child: _Connector(
                    progress: running ? (pos - i).clamp(0.0, 1.0) : 0,
                    line: line,
                    color: widget.stages[i + 1].color,
                  ),
                ),
            ],
          ],
        );
      },
    ));
  }
}

class _Node extends StatelessWidget {
  final PipelineStage stage;
  final double glow;
  final bool dim;
  final Color muted;
  const _Node({required this.stage, required this.glow, required this.dim, required this.muted});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = dim ? muted : stage.color;
    return Semantics(
      label: '${stage.label}: ${stage.detail}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.06 + 0.12 * glow),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.withValues(alpha: 0.25 + 0.55 * glow)),
        ),
        child: Row(children: [
          Icon(stage.icon, size: 15, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(stage.label, style: theme.textTheme.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              // A new detail (e.g. a new prediction) rises in instead of swapping.
              AnimatedSwitcher(
                duration: Motion.of(context, Motion.slide),
                switchInCurve: Motion.enterCurve,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
                    child: child,
                  ),
                ),
                layoutBuilder: (current, previous) =>
                    Stack(alignment: Alignment.centerLeft, children: [...previous, if (current != null) current]),
                child: Text(
                  stage.detail,
                  key: ValueKey(stage.detail),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: c, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Connector extends StatelessWidget {
  final double progress;
  final Color line, color;
  const _Connector({required this.progress, required this.line, required this.color});

  @override
  Widget build(BuildContext context) {
    final moving = progress > 0 && progress < 1;
    return SizedBox(
      height: 12,
      child: Stack(alignment: Alignment.center, children: [
        Container(height: 1.5, color: line),
        if (moving)
          Align(
            alignment: Alignment(-1 + 2 * progress, 0),
            child: Container(
              width: 7, height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
      ]),
    );
  }
}
