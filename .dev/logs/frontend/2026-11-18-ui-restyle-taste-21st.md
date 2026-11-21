---
title: UI restyle with taste skill rules and 21st.dev references
status: done
created: 2026-11-18
updated: 2026-11-18
area: frontend
---
## Request
"Enhance and upgrade the UI and frontend with taste skill and mcp 21 plugin."
The user chose: restyle the Flutter app (theme + key screens), not a web landing page.

## Actions
- The taste skill and 21st.dev output HTML/React only, so they were used for design rules and
  references, and the Dart was written by hand.
  - The taste skill's `start.mjs deal` palette script crashes (an ESM/CJS import bug inside the
    kit: `fx.js` named export `color`). The kit was not edited; its rules were applied by hand:
    no violet, one accent, one card style, one radius scale, real contrast, linked cards lift 2px,
    buttons press, no endless pulsing, plain sentence-case copy.
  - 21st.dev `get_inspiration`: the "Dashboard Sidebar" (Charcoal Ink / Alabaster palettes) and
    "Usage Dashboard" (bars turn amber near a limit, red over it) set the direction.
- `lib/core/constants/glass_constants.dart`: new tokens. Electric violet became cobalt `#2B72E0`;
  grounds, borders and text are neutral; status colours are muted; shadows are neutral; radius
  scale is 8/12/16. Token names are kept (legacy) so no rename across 35 files.
- `lib/core/theme/app_theme.dart`: the two duplicated light/dark builders were merged into one
  `_build(Brightness, _Palette)`. Space Grotesk headings, Inter text, JetBrains Mono labels.
  44px buttons; light theme now gets the switch styling it lacked; tooltip/snackbar/dialog themes.
- 27 files: old hard-coded palette hexes were remapped with one sed table (alpha kept), e.g.
  `2A2D4A→262B33`, `6B6F9A→8A929E` (dark muted text contrast 3.6:1 → 5.8:1).
- Bug fix: 210 styles used `fontFamily: 'JetBrainsMono'`, but the font was never bundled
  (its pubspec block was commented out), so they fell back to the default font. Bundled
  JetBrains Mono Regular/Medium/SemiBold/Bold (OFL, licence in `assets/fonts/`) and enabled it
  in `pubspec.yaml`. Removed 2 references to the also-missing Rajdhani.
- `widgets/glass_card.dart`, `widgets/metric_tile.dart`: 2px lift only when tappable, 1px border,
  one dark card colour (`#12151A`).
- `screens/shell/app_shell.dart`: removed the endlessly animating blurred violet/pink blob
  background (an 80-sigma full-screen blur); flat ground; single-accent rail with 10.5px labels
  (was 8px), press feedback and Semantics; banners use one `_Banner` widget with opaque tints
  (they were light-only fills in dark mode); fixed a double divider.
- `screens/dashboard/dashboard_screen.dart`: plain header (no gradient title or emoji), one
  `_Pill` style (no glows; the status pill no longer pulses), metric colours only where they
  carry meaning (RAM threshold, zombies), equal-height tiles (`IntrinsicHeight`), single-hue
  sparkline, prediction card on `GlassCard` (hover + click cursor), static preload badge.
- `screens/welcome/welcome_screen.dart`: rewritten with a plain headline and one fact line
  (75 °C default limit, checked in `system_monitor.dart`). Narrow windows now stack instead of
  overflowing. One-time entrance that respects reduced motion.
- Sign-in (`onboarding_screen.dart`), `create_account_screen.dart`, `forgot_password_screen.dart`:
  flat grounds, flat logo, sentence-case titles and buttons, theme-driven inputs and buttons,
  status boxes that work in dark mode, sign-in scrolls on small windows.
- Commands: `flutter analyze` (no issues), `flutter test` (79 passed),
  `flutter build windows --debug`, then the app was launched and its window screenshotted
  (dashboard, light mode).

## Outcome
Done. The dashboard was checked visually in light mode. No commit was made: the user has not
asked to push.

## Follow-ups
- Dark mode and the auth screens were not checked visually (the session was already signed in);
  look at them once.
- Other screens (RAM manager, logs, settings, profile, inference...) only got the token and
  colour remap; they still have local styling (uppercase labels, 1.5px borders, some glows)
  that could get the same treatment.
- The taste skill kit's `start.mjs` import bug is worth reporting upstream.
