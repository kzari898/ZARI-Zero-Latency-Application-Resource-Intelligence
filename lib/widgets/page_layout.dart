// ============================================================
//  widgets/page_layout.dart
//  One page frame for every screen in the shell: a header that
//  wraps its actions, a gutter that grows with the window, and
//  content that scrolls as a whole instead of being squeezed
//  into the window height.
// ============================================================

import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../core/constants/glass_constants.dart';
import '../core/motion/motion.dart';

/// Horizontal page margin, grown with the window.
double pageGutter(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return w < 1200 ? 24 : w < 1600 ? 32 : 44;
}

/// "PREDICTION ENGINE CONTROLS" -> "Prediction engine controls" (acronyms kept).
String sentenceCase(String t) {
  const keep = {'ai', 'ram', 'cpu', 'ml', 'id', 'uid', 'gb', 'mb', 'zari', 'tflite', 'csv', 'os'};
  final out = t.toLowerCase().split(' ').map((w) => keep.contains(w.replaceAll(RegExp(r'[^a-z]'), '')) ? w.toUpperCase() : w).join(' ');
  return out.isEmpty ? out : out[0].toUpperCase() + out.substring(1);
}

// ── Spacing tokens: every page takes its gaps and paddings from here ──
/// Space between sections on a page, and between cards stacked in a column.
const double kSectionGap = 20;

/// Inside a card that sits on the page: text in every card starts on the same line.
const EdgeInsets kCardPadding = EdgeInsets.all(24);

/// Inside a tile nested in a card.
const EdgeInsets kTilePadding = EdgeInsets.all(16);

/// Height of header actions and toolbar controls (buttons, pills, search, dropdowns).
const double kControlHeight = 40;

// ── Header ────────────────────────────────────────────────────
class PageHeader extends StatelessWidget {
  final String title;
  final String? eyebrow;
  final String? subtitle;

  /// Shown right after the title (a status chip, a count).
  final Widget? badge;

  /// Buttons and pills; they sit on the right and drop under the title when the page is narrow.
  final List<Widget> actions;

  const PageHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.badge,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[
          Text(eyebrow!, style: theme.textTheme.labelMedium),
          const SizedBox(height: 6),
        ],
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 8,
          children: [
            Text(title, style: theme.textTheme.headlineLarge?.copyWith(fontSize: 30)),
            if (badge != null) badge!,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!, style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14)),
        ],
      ],
    );
    if (actions.isEmpty) return heading;

    // One height for every action, so pills and buttons line up on the same row.
    final actionBar = Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [for (final a in actions) SizedBox(height: kControlHeight, child: a)],
    );
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 820) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [heading, const SizedBox(height: 16), actionBar],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: heading),
          const SizedBox(width: 24),
          actionBar,
        ],
      );
    });
  }
}

// ── Scrolling page ────────────────────────────────────────────
/// Header, then [sections] stacked, then [slivers] for long
/// lists (built lazily). The whole page scrolls; nothing is pinned to the
/// window height, so a short window never squeezes a card.
class PageScaffold extends StatelessWidget {
  /// Entrance id: sections arrive one after another on the first visit only.
  final String id;
  final PageHeader header;
  final List<Widget> sections;
  final List<Widget> slivers;
  final ScrollController? controller;

  const PageScaffold({
    super.key,
    required this.id,
    required this.header,
    this.sections = const [],
    this.slivers = const [],
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final g = pageGutter(context);
    return CustomScrollView(
      controller: controller,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(g, 10, g, 24),
          sliver: SliverToBoxAdapter(child: Entrance(id: id, child: header)),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: g),
          sliver: SliverList.separated(
            itemCount: sections.length,
            separatorBuilder: (_, __) => const SizedBox(height: kSectionGap),
            itemBuilder: (_, i) => Entrance(id: id, index: i + 1, child: sections[i]),
          ),
        ),
        for (final s in slivers)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(g, sections.isEmpty ? 0 : kSectionGap, g, 0),
            sliver: s,
          ),
        SliverToBoxAdapter(child: SizedBox(height: g + 8)),
      ],
    );
  }
}

// ── Responsive split ──────────────────────────────────────────
/// Columns side by side when the page is at least [breakpoint] wide,
/// stacked full-width otherwise. Children keep their natural height.
class SplitRow extends StatelessWidget {
  final List<Widget> children;
  final List<int>? flex;
  final double breakpoint;
  final double gap;

  /// Side by side, every column takes the tallest one's height, so card bottoms line up.
  /// Children must not use LayoutBuilder (it can't report an intrinsic height).
  final bool equalHeight;

  const SplitRow({
    super.key,
    required this.children,
    this.flex,
    this.breakpoint = 960,
    this.gap = kSectionGap,
    this.equalHeight = false,
  }) : assert(flex == null || flex.length == children.length);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < breakpoint) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(height: gap),
              children[i],
            ],
          ],
        );
      }
      final row = Row(
        crossAxisAlignment: equalHeight ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(flex: flex?[i] ?? 1, child: children[i]),
          ],
        ],
      );
      return equalHeight ? IntrinsicHeight(child: row) : row;
    });
  }
}

// ── Stacked cards ─────────────────────────────────────────────
/// Cards in one column with the page's section gap between them.
class Stacked extends StatelessWidget {
  final List<Widget> children;
  const Stacked({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: kSectionGap),
            children[i],
          ],
        ],
      );
}

// ── Auto grid ─────────────────────────────────────────────────
/// Tiles flow into as many columns as fit at [minTileWidth], balanced so the
/// last row is never a lone tile (7 tiles at 5 per row become 4 + 3).
/// Tiles in a row share the tallest tile's height.
class AutoGrid extends StatelessWidget {
  final List<Widget> children;
  final double minTileWidth;
  final double gap;

  const AutoGrid({
    super.key,
    required this.children,
    this.minTileWidth = 180,
    this.gap = 12,
  });

  /// Columns for [n] tiles in [width]: as many as fit, then evened out across rows.
  static int columnsFor(int n, double width, double minTileWidth, double gap) {
    if (n == 0) return 1;
    final fit = math.max(1, ((width + gap) / (minTileWidth + gap)).floor());
    final rows = (n / math.min(fit, n)).ceil();
    return (n / rows).ceil();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = columnsFor(children.length, c.maxWidth, minTileWidth, gap);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var start = 0; start < children.length; start += cols) ...[
            if (start > 0) SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < cols; j++) ...[
                    if (j > 0) SizedBox(width: gap),
                    Expanded(
                      child: start + j < children.length ? children[start + j] : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    });
  }
}

// ── Card around a lazy list ───────────────────────────────────
/// The card surface ([GlassCard]'s look) drawn around slivers, so a long
/// table scrolls with the page and only builds the rows on screen.
class SliverCard extends StatelessWidget {
  final List<Widget> slivers;
  const SliverCard({super.key, required this.slivers});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: isDark ? GlassConstants.darkCard : GlassConstants.cardBackground,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: isDark ? GlassConstants.darkBorder : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      sliver: SliverMainAxisGroup(slivers: slivers),
    );
  }
}
