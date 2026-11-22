---
title: UI motion upgrade, phases 0-4 (built from the plan)
status: done
created: 2026-11-22
updated: 2026-11-22
area: frontend
---
## Request
"Do according to the order and inform me at last, ask no questions": carry out the plan in logs/frontend/2026-11-22-ui-motion-upgrade-plan.md.

## Actions
- Commits first (local branch `ui-motion`, not pushed): d31a8b4 engine fix (2026-11-22 backend work), edabf06 the 2026-11-18 restyle. assets/models/zari_rf.tflite left uncommitted (not this work).
- Phase 0: new lib/core/motion/motion.dart: tokens (hover 150/120, press 90, panel 200, slide 240, enter 520, stagger 60, chart 600, live 350, count 1000), curves, `Motion.reduced` (Windows animation effects off OR ZARI not the focused window), `Entrance` (once per session per id, stagger, optional rise), `AnimatedNumber` (keeps the caller's text shape; 1 s count-up once, 350 ms updates), `Skeleton` (shimmer), `Reveal` (messages slide open). GlassCard/MetricTile: shared timings, 0.985 press scale, MetricTile values count. Route transition: fade + 8 px rise (was 0.95 scale).
- Phase 1: sidebar highlight slides between items (one pill, AnimatedPositioned; item height grows with text size), icon nudge. Dashboard: sections enter once (was a 700 ms fade on every visit); header pill shows the engine's real state (was a fixed "ZARI ACTIVE"); RAM gauge colour eases across 65/85 %, ring + bars + numbers glide; new lib/widgets/engine_pipeline_flow.dart (Context -> model -> Preload -> Ready, one pulse per engine update) in the engine card; prediction name rolls in, confidence counts, preload badge scales in; activity rows have stable ids and new ones slide in once; chart loading = skeleton.
- Phase 2: page fades -> Entrance on RAM manager, inference, green mode, logs, scheduler, safety, zombie. RAM: bar colour eases, numbers count, clear button spinner -> check (1.5 s). Zombie: new cards slide in, killed card collapses, kill button swap, "all clear" scales in. Inference: endless glowing badge -> one scale-in, app name rolls, confidence ring/top-5 bars glide. Safety: values count, bars glide with a tick at the limit (75 °C / battery threshold). Green mode: endless 1.8 s glow pulse removed; one bloom ring when switched on; leaf/title swap. Logs: skeleton rows, first-screen rows slide in (never on scroll), filter cross-fade, stat chips count. Scheduler: new rules slide in, count. Accuracy chart: draws in once per session, stats count.
- Phase 3: welcome: logo, headline lines rising out of masks, text, chips, a looping demo of the pipeline (3.2 s, still under reduced motion), action card. Sign-in / create account / forgot password: errors open with `Reveal`, buttons swap label/spinner. Permissions wizard: dots glide, paging on the shared curve (jump under reduced motion). Settings: page entrance, each switch row shows "Saved" for 1.5 s. Profile, chatbot: page entrance; chat: the latest messages rise in. Hero for the avatar not done: the rail is outside the shell's page navigator, so Hero cannot fly between them.
- Removed unused packages: glassmorphism, lottie, animated_text_kit (0 imports). No new dependency.
- Phase 4: tests test/motion_test.dart (9): number format/parse, count-up, reduced motion, Entrance once per session, pipeline pulse only per update and never when stopped/reduced, status ring once on change, motion rests when unfocused. flutter analyze clean, flutter test 88/88 (+9 new). Windows debug + release builds; screenshots of dashboard, safety, green mode (scratchpad).
- Performance (release build, idle, % of one core): first version dashboard 28.1, safety 13.0, settings 1.8; with all motion forced off (temporary build, reverted) dashboard 1.9. Fixes: status ring repeating -> one ring on change; RepaintBoundary around pipeline, ring, sparkline; pulse 1.4 s -> 0.8 s; live updates 600 -> 350 ms; motion rests when ZARI is not focused. After: dashboard 15.8 focused / 3.9 with another window in front, safety 1.7, settings 1.3.

## Outcome
All five phases done; app builds and runs; tests pass. Not checked: dark mode, welcome and auth screens visually (session was signed in), Windows "Animation effects" off on a real machine (covered by tests only).

## Follow-ups
- RAM manager "Reclaimed ~N MB" is clamped to at least 150 MB (`clamp(150.0, 2048.0)`), so it can report memory that was not freed. Not changed.
- Safety info text says "Default is 40°C" while the default is 75 °C. Not changed.
- Inference fallback snapshot uses fixed Wi-Fi "HomeNet" / Bluetooth values when the engine is not running. Not changed.
- Lottie empty-state art was planned; no Lottie files exist, so built-in animations were used and the package removed.
- Say "push" to merge `ui-motion` into main.
