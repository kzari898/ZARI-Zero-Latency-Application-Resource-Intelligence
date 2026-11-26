---
title: Premium UI revamp, opening video removed, split auth screens
status: done
created: 2026-11-26
updated: 2026-11-27
area: frontend
---
## Request
1. "Elevate the UI, use a premium quality approach, give me the revamped UI, it should look premium."
2. Mid-task: "remove the starting video, change the login sign up screen and also the taglines in signup screen, take reference from dribbble."

## Actions
Design system (reaches every screen):
- `core/theme/app_theme.dart`: one family (Inter) for headings, text and labels; tighter display tracking; Space Grotesk and the theme's JetBrains Mono labels removed. Eyebrow labels = Inter 600, tracked 0.9.
- Removed `fontFamily: 'JetBrainsMono'` from 210 styles in 26 files (perl one-off); text now inherits Inter. Kept the bundled mono font for one use: IDs in profile `_DetailRow(mono: true)`; pubspec comment updated.
- Tabular figures only in `AnimatedNumber` (motion.dart): Inter's `tnum` also widens '-' and '.', so a global setting made "Next - app" (seen in a screenshot, then fixed).
- `glass_constants.dart`: radius 10/14/18 (was 8/12/16), layered soft shadows, softer light hairline, `darkCard`/`darkBorder` + `cardSheen()` (top-lit gradient on dark cards).
- `glass_card.dart`, `metric_tile.dart`: sheen in dark; tile label sentence case with small icon on the right; figure 28 px w600 in the text colour, colour only when the caller passes a status colour; 2-line subtitles.
- `status_indicator.dart`: sentence-case labels; style now built on the inherited DefaultTextStyle (AnimatedDefaultTextStyle replaces, so it had lost the font).
- Page titles on 10 screens: "S A F E T Y"-style uppercase + letterSpacing 4-5 -> sentence case; gradient ShaderMask titles (profile, settings) -> plain. Script: scratchpad titles.py.
- `screens/shell/app_shell.dart` v4: 236 px labelled sidebar grouped Monitor / Intelligence / Account, brand lockup, sliding highlight with accent bar, light/dark toggle in the footer (uses existing themeModeProvider.toggle). Below 1280 px window width it collapses to a 76 px icon rail with tooltips (min window is 1024). Static radial accent light behind the content.
- Dashboard: header eyebrow + 32 px title; pills are white/hairline with sentence-case labels ("Engine live", "Standard mode"); RAM figure neutral unless >65 % (amber) / >85 % (red); tile labels shortened ("Accuracy", "Hit rate · 7d", "Time saved" + "estimated" in subtitle).

Opening video removed:
- Deleted route `/opening` + `AppRoutes.opening`; initial route is now `/welcome` (signed-in users are redirected to the dashboard by the existing rule).
- `main.dart`: removed `WindowsVideoPlayer.registerWith()`; pubspec: removed `video_player`, `video_player_win`, `assets/videos/`.
- Moved (untracked, local only) to `.dev/rough/legacy/opening-video/`: opening.mp4 (20 MB), README.txt, video_opening_screen.dart.

Auth screens (Dribbble split-screen pattern, built from known patterns, no page fetched):
- New `lib/widgets/auth_split_layout.dart`: inset dark brand panel (static glows + dot grid) with per-screen tagline, a "Next up" preview card cycling 3 labelled example predictions every 3.2 s (still under reduced motion), trust row (on-device model, pauses at 75 °C, quiet hours); form side with top-right switch link and "Secured by Firebase Authentication" footer. Panel hides below 960 px. Helpers: AuthHeader, AuthFieldLabel, AuthSwitchLink, AuthLogo.
- Welcome, sign in (`onboarding_screen.dart`), create account, forgot password moved onto it. Labels above fields, password show/hide on sign-in, forgot link beside the password label. Logic unchanged.
- Taglines: welcome "Your next app, loaded before you open it."; sign in "Pick up where you left off." / "Welcome back"; sign up "Stop waiting on apps to open." / "Create your account" / "Two minutes to set up. Faster every day after."; activation "One click left."; forgot "Locked out? It happens."

Checks:
- `flutter analyze` clean; `flutter test` 89 passed; `flutter build windows --release` OK.
- Screenshots (light + dark): dashboard + sidebar, welcome, sign in, sign up, forgot password. The signed-in auth screens were captured with a temporary build (initial route sign-in, auto-redirect skipped); both edits reverted and the final build rebuilt and checked.
- Theme left in light mode (the user's setting) after the dark check.

## Outcome
Done. Not committed (no push requested). Working tree has the changes plus the staged deletion of the video files.

## Follow-ups
- Other screens (RAM, logs, inference, settings...) get the new type, cards, titles and sidebar but keep their own inner layouts; uppercase eyebrow card titles remain by design.
- Force-closing the app can drop the Firebase desktop session (it opened on welcome once after a forced kill); a normal close keeps it.
- The 2026-11-22 motion log's follow-ups (RAM "reclaimed" clamp, Safety text "Default is 40°C") are still open.
