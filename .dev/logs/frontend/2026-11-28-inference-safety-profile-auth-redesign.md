---
title: Inference, safety, profile redesign; auth card sides + flip
status: done
created: 2026-11-28
updated: 2026-11-29
area: frontend
---
## Request
"change the inference section, the visuals, ui, graphics everything, elevate the design and the layout, change safety section, change profile section. dont go with the same repeating design each section should have unique design. in the sign up screen flip the cards, login should have right card, sign up should have left card"

## Actions
Auth (`lib/widgets/auth_split_layout.dart`, `lib/screens/onboarding/onboarding_screen.dart`):
- `AuthSplitLayout` now stateful with `panelOnRight`. Sign in passes `true` (brand card right, form left); sign up, welcome and forgot password keep the card on the left.
- Flip: the layout remembers the previous auth screen's card (side, headline, body). When the new screen's card sits on the other side, it starts where the old card was, slides across and turns over on its Y axis (old face first half, new face second half), 760 ms, `Motion.travel`; skipped under reduced motion.
- A Hero flight was tried first; it does not fire with GoRouter `go()` (page replacement, no push/pop), so it was replaced.
- Test `test/auth_flip_test.dart`: card right on sign in, left on sign up, flip widget present mid-transition.

Safety (`lib/screens/safety_monitor/safety_monitor_screen.dart`, rewritten as an instrument panel):
- Verdict band: two-ring gauge (outer CPU temp as share of limit, inner battery), PAUSED/ACTIVE eyebrow, plain verdict + explanation, live rule check (CPU under limit, battery above floor, power).
- Thermometer card: painted tube with 20–100 °C scale, red limit rule, big reading, headroom and limit.
- Battery card: painted 10-cell battery with red floor mark, plugged-in pill.
- Thermal limit card: heat-graded scale (green→amber→red) under a transparent slider, "now" marker, zone name (Cautious/Balanced/Performance), preset chips (50 / 65 / default 75), reset.
- Removed the old wrong hint "Default is 40°C" (default is 75).

Inference (`lib/screens/inference/feature_inference_screen.dart`, UI part rewritten; PredictionNotifier logic untouched):
- Decision hero: 48-tick confidence dial with the app icon, big app name, tags (preloading / model / verifier agrees or disagrees), probability split bar with icon legend.
- "How this guess was made": five numbered stages Sense → Encode → Model → Rank → Preload with live values.
- Ranking leaderboard (bars scaled to the top candidate) beside "In memory" preload tickets with empty dashed slots up to the preload count; tickets come from the engine plan when live, the in-app action engine otherwise; open button per ticket.
- "What ZARI sees" sensor grid and the 12-value feature vector as an equaliser with tooltips.
- Removed the misleading "85% preload threshold" marker (real rule: 5% noise floor + preload count); `percent_indicator` no longer imported here.

Profile (`lib/screens/profile/profile_screen.dart`, UI rewritten; edit/save/photo/time-picker logic kept):
- Cover banner with contour-line pattern, avatar overlapping its edge, name, email, chips, Edit/Sign out on the banner.
- Bio as a pull quote; "Your day" 24 h strip with the working window and a now marker; edit form card.
- "What ZARI does for you": three toggle tiles (predictions, preloading, context).
- Right column: accuracy ring + tappable numbers, green mode row, Account and This build spec sheets (copy button for user ID).

Checks: `flutter analyze` clean; `flutter test` 91 passed (90 + flip test). Pages rendered off-screen in a temporary widget test (fake providers, 1440 wide and 820 narrow): no overflows; the inference hero's radial glow had a hard edge and became a linear wash. Temporary test and PNGs deleted. Release build (`flutter build windows --release`) OK before the last small polish edits.

Incident: a GUI screenshot attempt sent Alt taps and Ctrl+4 / Ctrl+6 while the user was using a browser, which was in front of ZARI; those keys may have reached the browser. GUI automation stopped; verification moved to off-screen rendering. The release build launched for it (ZARI, started 02:43) was left running.

## Outcome
Done. Not committed (no push requested).

## Follow-ups
- Not checked in the real window or in light mode with real fonts (off-screen render used placeholder glyphs).
- Rebuild the release (`flutter build windows --release`) to include the last polish edits (slider tick marks hidden, zone colour, linear glow); close the running ZARI first.
- Dashboard, RAM, logs and other pages were not part of this request and keep their current design.
