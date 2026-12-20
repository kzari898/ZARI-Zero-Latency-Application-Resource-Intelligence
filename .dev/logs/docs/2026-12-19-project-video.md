---
title: 3-minute project video for industrial evaluation (brag + motion graphics)
status: done
created: 2026-12-19
updated: 2026-12-19
area: docs
---
## Request
Turn the screen recording in `Project recording/` into a professional, crisp 3-minute video using the "brag" skill and motion effects, for the industrial evaluation. Not cartoonish. Save it in a folder named "project video". Mid-task addition: credit all team members and the supervisor at the end.

## Actions
- Found the brag skill (latent-spaces/brag, 29K installs) with `npx skills find`; cloned to the session scratchpad and read it (not installed). On Opus 5.5 it routes to brag-slim; followed that, with the length raised to 180 s as asked. No "motion effects" skill installed; the motion work (mask reveals, push-ins, dip-to-black cuts, animated charts) is done in the renderer.
- No ffmpeg on the machine: fetched imageio-ffmpeg into a throwaway venv in the scratchpad (system and project untouched). Downloaded Urbanist (OFL, the app's UI font) to the scratchpad; JetBrains Mono taken from assets/fonts.
- Read: recording (1:55, silent, 1918x1078 30 fps), README, model_comparison/README.md, lib/core/theme/app_theme.dart, glass_constants.dart, ZariBackend.csproj, .dev/rough/thesis/build_complete_report/make_certificate.py (team names, registration numbers, supervisor).
- Created in `Project recording/project video/`: brag-plan.md, share-copy.txt, work/music.py (original 96 BPM score), work/render.py (Pillow + ffmpeg frame renderer), work/music.wav.
- Privacy: left out the Profile page (name/email/age), settings rows with the account email (src 87-97 s) and the Behavioral-logs list (home Wi-Fi names).

## Outcome
- `Project recording/project video/ZARI Project Video.mp4`: 3:00.00, 5,400 frames, 1920x1080 30 fps H.264 + AAC 256k, 47.5 MB. Poster (settled title card) baked in as frame 0; also saved as poster.jpg.
- Structure: hook, title, problem, pipeline, 3 sections of real footage with lower thirds (Predict / Protect / Control), results KPIs, 11-model benchmark chart, tech stack, claim, credits (Muhammad Huzaifa Samad, Muhammad Amir Zarmaan Ullah Khan, supervisor Ms. Sara Ali, Dept. of CS, COMSATS Islamabad).
- Checked: stills of every scene and of transitions before render; frame count and frames at known times from the final file.
- The scratchpad copies of ffmpeg and Urbanist are temporary; re-running work/render.py needs an ffmpeg path and a font dir with Urbanist.ttf + JetBrains Mono.

## v2 / v3 (same day)
- v2 ("make it interesting"): 8-shot beat-cut opening montage (PREDICT / LEARN / PROTECT / CONTROL), guided camera zooms with outlined highlights, whip transitions, slow drift on cards, title light sweep; music reworked (montage drive, breakdown, snare-roll build, claps, whooshes and ticks taken from picture cues in work/events.json).
- v3 ("add text so viewers know what the app is doing"): every demo scene is split, demo in a framed window on the right, explanation on the left (section, title, lead, numbered points). Each point lights up with the demo and the camera zooms to the matching spot, which carries the point's number. Timeline rebalanced (short clips lengthened, cards shortened) to give the text reading time; still 180 s on the beat grid.
- Clip ends trimmed before page crossfades found while checking: scheduler 62.45 s (green mode fades in), green mode 70.9 s, assistant 71.35-74.0 s (Profile page with name/email fades in at ~74.2 s).
- Final: `ZARI Project Video.mp4` replaced with v3: 3:00.00, 5,400 frames, 79.5 MB. Poster re-taken from v3 title card.
- v4: removed the "Built with" (tools and technologies) card; its 10 s went to problem, pipeline, results, chart and credits. Dashboard point 3 was outlining a panel that scrolls (src 5.5-9.0 s); retargeted to the Prediction accuracy graph, static from 9.0 s, with the last frame held 1.9 s so the point can be read ("Checks each guess within 7 minutes: 10 correct, 1 missed."). Final file: 3:00.00, 5,400 frames, 78.2 MB.

## Follow-ups
- Re-roll a scene, change captions, or add narration on request.
