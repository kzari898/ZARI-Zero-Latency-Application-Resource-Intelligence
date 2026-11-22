---
title: UI motion upgrade plan
status: done
created: 2026-11-22
updated: 2026-11-22
area: frontend
---
## Request
"UI feels too dull, no animations, nothing. Use all the AI plugins and draft a plan. Don't ask me anything; I will tell you what to do."

## Actions
- Read: .dev/logs/frontend/2026-11-18-ui-restyle-taste-21st.md, pubspec.yaml, lib/core/router/app_router.dart (shell routes), lib/screens/dashboard/dashboard_screen.dart (structure), line counts of lib/.
- Counted motion in lib/: AnimationController in 13 files (mostly hover lift and one-off), Animated* 34, TweenAnimationBuilder 5, Hero 0, Lottie 0, Shimmer 0, AnimatedTextKit 0. assets/lottie and assets/images are empty.
- Skills/plugins used: taste-skill (motion.md tokens and rules), 21st.dev get_inspiration + search (references below), plus dataviz / frontend-ui-engineering / run / review skills assigned to phases.
- No code changed.

## Diagnosis: why it feels dull
1. The 2026-11-18 restyle correctly removed the blurred blob background, glows and endless pulsing, but put nothing in their place. What is left: a 2px card lift and a fade + 0.95 scale between routes.
2. Live data changes silently: numbers jump, the sparkline redraws, a new prediction just swaps text. The engine runs every 3 s, but nothing on screen shows that.
3. lottie, shimmer and animated_text_kit are installed but used 0 times. Loading states are blank or a spinner.
4. No moment anywhere, nothing that makes a screen memorable (the taste skill asks for one per screen).

## Motion rules (taste-skill motion.md, translated to Flutter)
- Tokens in one file `lib/core/motion/motion.dart`: hover in 150 ms / out 120, press 90, panel 200, indicator slide 240, count-up 1000 (max 1200), chart/image 600, loop cycle 2.5-4 s. Curves: UI ease-out Cubic(.2,.8,.2,1); entrance Cubic(.22,1,.36,1); travel Cubic(.65,0,.35,1); loops linear.
- Motion only where something happens: navigation, a data change, a state change (engine on/off, safety block, prediction changed). No decorative infinite pulsing; the only loops show "live" (engine running) and stop when the engine stops or the window is unfocused.
- Each screen enters once (first open per session, not every revisit) and has one "moment". No fade-in-on-scroll of every card.
- Reduced motion: when `MediaQuery.disableAnimations` is set (Windows "Animation effects" off), everything shows its final state with no travel.
- Performance: RepaintBoundary around live widgets, no full-screen BackdropFilter, 60 fps at 1080p, checked with the performance overlay.
- No new dependency: built-in implicit animations + TweenAnimationBuilder, plus the already-installed shimmer and lottie. Drop animated_text_kit/glassmorphism if they stay unused.

## 21st.dev references (React, read only; Dart written by hand)
- Animated Sidebar (unlumen/sidebar-001): spring hover highlight + sliding active indicator, for the nav rail.
- Analytics Bento (romanvasnev/analytics-bento): count-ups, chart scrub, live tooltips, for the dashboard metrics and charts.
- Animated Dashboard Card (isaiahbjork): blur-in entrance, for the prediction card.
- Sidebar Dashboard Skeleton (cnippet-dev/v-skeleton-8): skeleton matching the layout, for first load.
- Advanced Stats (uilayout): animated area chart draw-in, for the accuracy chart.

## The plan

### Phase 0: foundation (small, everything else uses it)
- `lib/core/motion/motion.dart`: tokens, curves, `Motion.reduced(context)`.
- Shared widgets: `Entrance` (fade + 8 px rise, staggered index, once per session), `AnimatedNumber` (count/roll between values, keeps units like MB/%/°C), `Skeleton` (shimmer, shaped like the real card), `Pressable` (1 px step on hover, 0.985 press scale).
- Route transition: replace the 0.95 scale with a shared-axis fade + 8 px slide (240 ms), which reads better on desktop.

### Phase 1: shell + dashboard (biggest visible win)
- Nav rail: sliding active pill (240 ms), hover highlight, icon nudge on select.
- Dashboard first open: header, then metric tiles staggered 60 ms, then cards.
- Metric tiles: values count/roll on change (RAM, CPU temp, hit rate, warmed MB); colour eases across thresholds (RAM amber/red, temp near the 75 °C limit).
- RAM gauge: arc/bar fills to the new value.
- Sparkline: new points slide in (fl_chart animation duration); a small "live" ring on the last point while the engine runs.
- **Dashboard moment:** the engine pipeline card as a diagram (Context → Forest + DNN verifier → Preload → Toast) with a pulse running along the line on each engine tick. When the prediction changes, the app name rolls in, the confidence bar fills, the top-3 list re-orders in place, and the agree/disagree badge flips.
- Activity feed: only new rows slide in at the top.
- Engine status pill: running / blocked / stopped cross-fades its colour and label (no pulse).

### Phase 2: data screens
- RAM manager: bars animate to new values; after a clean-up the freed MB counts up; killed rows collapse.
- Zombie detector: scan progress sweep; results appear as they are found (a real event); kill = row collapses.
- Inference: probability bars glide between ticks; changed features highlight briefly; model vs verifier badge flips.
- Safety monitor: temperature gauge with a 75 °C marker; crossing it eases to amber/red and the block banner slides in.
- Green mode: switching it on is this screen's moment: tint eases over 400 ms and energy saved counts up.
- Logs: new lines slide in; rows expand with AnimatedSize; filter chips animate.
- Scheduler: adding/removing a rule slides; time blocks resize smoothly.
- Charts (accuracy_chart_card etc., dataviz skill): draw-in once on first view (600-800 ms), smooth transitions on update, tooltip follows the pointer, one palette.

### Phase 3: welcome, auth, settings, profile, chatbot
- Welcome: hero entrance (headline rises line by line, 700 ms, then the action) and one Lottie of apps being warmed (free LottieFiles asset, licence noted).
- Sign in / create account / forgot password: animated focus ring; the button morphs label to spinner to check; errors slide in under their field.
- Permissions wizard: step indicator slides; steps move on a horizontal shared axis.
- Settings: sections expand with AnimatedSize; "saved" check swaps in place for 1.5 s.
- Profile: avatar Hero from the rail to the profile screen.
- Chatbot: 3-dot typing indicator, answer streams in, bubbles rise in from the bottom.
- Empty/error states (no prediction yet, no zombies, offline): small Lottie + one line each.

### Phase 4: check and polish
- Reduced-motion pass (Windows animation effects off), keyboard focus rings, light and dark screenshots of every screen (also closes the 2026-11-18 follow-up), performance overlay at 60 fps, `flutter analyze`, `flutter test`, ponytail-review / code-review of the diff.

## Plugins per phase
- taste-skill: motion tokens and rules (all phases). Its `start.mjs` palette script crashed last time; the current palette stays.
- 21st.dev MCP: the references above; more look-ups per screen as needed.
- dataviz: chart motion, colours, tooltips (phases 1-2).
- frontend-ui-engineering: loading/empty/error states, accessibility, reduced motion (all).
- run: launch the Windows app and screenshot each screen after every phase.
- test-driven-development: tests for AnimatedNumber formatting, once-per-session Entrance, reduced motion.
- ponytail-review / code-review: after each phase.

## Order and size
0 -> 1 first (most visible). 2, 3 in any order. 4 last. Rough size: P0 small, P1 medium, P2 medium-large, P3 medium, P4 small.

## Outcome
Plan drafted, then carried out in full on the user's go: see logs/frontend/2026-11-22-ui-motion-upgrade.md.

## Follow-ups
- The 2026-11-18 restyle (37 files) is still uncommitted. Commit/push it first so the motion work is its own diff.
- Lottie files have to come from LottieFiles (free licence) or be made; none in the repo.
