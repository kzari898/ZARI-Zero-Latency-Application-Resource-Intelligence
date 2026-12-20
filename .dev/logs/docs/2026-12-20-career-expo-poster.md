---
title: Career Expo banner (landscape, 3 x 2 ft) and cards (4 per A4) with QR codes
status: in-progress
created: 2026-12-20
updated: 2026-12-20
area: docs
---
## Request
Design only the poster/banner for the Career Expo (Tue 22 Dec 2026, 8:30 AM), following the supervisor's instructions, with QR codes for everything (CVs, video, poster, all in one / project page).

## Actions
- Created `Poster/ZARI Career Expo Poster.pdf` (24 x 36 in, 1 page, vector text and codes) and a `.png` preview.
- Source: `Poster/source/poster.html`, `build.py` (makes QR codes, prints with Chrome, checks size and scans all 5 codes), `Urbanist.ttf`, two app crops from the 11 Dec screenshots.
- QR codes are 101 mm square on white and use short links on our own Firebase Hosting, so targets can change after printing: `/expo`, `/video`, `/poster`, `/huzaifa`, `/zarmaan`.
- Hosting files prepared, NOT deployed: `firebase.json` rewrites, `public/expo/index.html`, `public/video/index.html`, `public/files/` (CVs + poster; git-ignored because the CVs hold phone numbers).
- Firebase `redirects` did not fire in the local emulator, so rewrites and a forwarding page are used.

## Cards (follow-up request, same day)
- `Poster/ZARI Career Expo Cards (4 per A4).pdf` + `.png`: A4 portrait, 4 cards of 105 x 148.5 mm, dashed cut lines. Codes: All in one (36 mm), one per CV (25 mm).
- Source: `Poster/source/cards.html` (sheet), `card.html` (one card). `build.py` now builds poster and cards and scans all codes (5 + 12); poster output unchanged.
- LinkedIn is not on the cards: neither CV has a LinkedIn link. Fill `LINKEDIN` in `build.py` and re-run.

## v2 (same day): sir's page link, CV codes, more interesting poster
Supersedes the code list, hosting pages and LinkedIn notes above.
- User gave the project page (https://cui-career-expo.pages.dev/fa26/zari/) and chose CV PDFs instead of LinkedIn.
- Codes on poster (105 mm) and cards are now three: project page (direct), `/huzaifa` and `/zarmaan` on our Firebase Hosting. Separate video and poster codes dropped: sir's page will hold both.
- Removed `public/expo`, `public/video`, `public/files/zari-poster.pdf` and the `/poster` rewrite (all created today, never deployed).
- New hero: 3D key field with one lit key and a pointer. `Poster/source/scene.html` (three.js from CDN), `render_scene.py` -> `hero.jpg` (3600 px). New headline "Ready before you click."; steps and second screenshot replaced by four short facts.
- Sir's page abstract says 75.6% of launches were prepared (2 Dec figure); the app showed 29.2% on 19 Dec.

## v3 (same day): Z in the QR codes, redesigned card
- `qr_svg()` in `build.py` puts the Z tile in the middle of every code (9 x 9 of 37 modules, error correction H). Codes: 104 mm on the poster, 29 mm on the cards.
- Card now has the 3D scene in an inset panel (5 mm from the cut line, so normal printers do not clip it) and the poster headline.
- Scan-tested: all codes by `build.py`; card codes also small, blurred, rotated, tilted and dimmed (15 of 15 read). Not yet tried on a real phone.

## v4 (same day): less content on the poster
- Poster now holds only: name, headline, one sentence, the Word timing bars, three codes, plus university and supervisor. Removed the app screenshot, the four facts and "Built with"; 95.3% / 63.6% are no longer on the poster.
- Scene re-rendered closer, taller (3600 x 3348) and brighter. The card keeps the earlier wide render, saved as `hero-card.jpg`; `scene.html` now only produces the poster's `hero.jpg`.

## v5 (same day): the burst scene
- New poster scene: the app key has launched out of the keyboard on a beam of light with coloured app keys around it, while the pointer is still arriving. Text unchanged from v4.
- `render_scene.py` now renders two layers: `hero.jpg` (behind the headline) and `hero-front.png` (transparent, in front of it). Cards unchanged (`hero-card.jpg`).

## v6 (same day)
- Pointer scaled from .4 to .26; timing bars moved up and slimmed; row of four facts added (Learns you, Predicts with 95.3%, Protects, Built with).

## v7 (same day)
- Info text 9.6 -> 12 mm (headings 14.5 -> 17 mm) with shorter wording; headline 101 -> 92 mm and scene moved up 20 mm to make room.
- Pointer made shorter twice more: scale .26 -> .2 -> .14, tail cut by 40%.
- Scene: coloured light trails behind the flying keys and a shockwave ring.

## v8 (same day): professional version
- Flying keys, trails, ring and confetti removed on request. Back to the v4 scene (one lit key in a dark keyboard, single layer) with a small pointer; headline, bars, facts and codes as in v7.
- Burst version (source, layers, PDF) kept in `.dev/rough/poster-burst-version/`.

## v9 (same day): product-led professional poster
- 3D scene dropped. New layout: dark band with header, one-line headline and the real dashboard (11 Dec screenshot, cropped above the KPI tiles, so the 36.4% live hit rate is not visible); white area with three results, "How it works" in four steps, built with / supervisor, three codes.
- 6,927 snapshots: `model_comparison/README.md`, 10 Dec run.
- `Poster/source` now needs only poster.html, dashboard.png, build.py, card files and the font. The keyboard version (scene.html, render_scene.py, hero.jpg, PDF) is in `.dev/rough/poster-keyboard-version/`. Cards unchanged (still the keyboard scene).

## v10 (same day): reverted to v8
- User asked to revert the last poster change: v8 (keyboard, one lit key, small pointer) restored from `.dev/rough/poster-keyboard-version/`. The v9 dashboard version is kept in `.dev/rough/poster-dashboard-version/`. Cards match the poster again.

## v11 (same day): lighter picture, dimmer colour
- User asked for a lighter image and slightly dimmer colour. scene.html: lighter grey keys, more ambient light, softer aqua, main key kept brightest, top fade ends higher. poster.html: bar and fact headings #93F1F7 -> #9AD3D8. Logo and codes keep the brand aqua.
- The darker version stays in `.dev/rough/poster-keyboard-version/`. Cards not changed: they still use the darker picture.

## v12 (same day): landscape banner, picture a bit darker
- User: landscape 2 x 3 ft banner, picture section a bit darker, professional. Page is now 914.4 x 609.6 mm (3 ft wide, 2 ft high): headline left, keyboard right, Word bars, facts and codes (104 mm) full width. Wording unchanged.
- scene.html: darker keys and less light than v11, reframed for the wide picture; final render `render_scene.py 5400 64`. build.py checks the new size and code positions.
- Portrait v11 (source + PDF) kept in `.dev/rough/poster-portrait-version/`. Cards unchanged.

## Cards v3 (same day): match the landscape banner
- A4 landscape, 4 cards of 148.5 x 105 mm. Each card is a small version of the banner: same picture (`hero.jpg`), headline and sentence, plus the university line; three 28 mm codes with names and GitHub links below.
- Stress test on one card's codes (small, blurred, rotated, tilted, dim): 15/15. Old portrait cards and `hero-card.jpg` are in `.dev/rough/cards-portrait-version/`.

## Figures on the poster
- Word 3,288 ms cold vs 1,057 ms cached: log of 12 Nov (preload-count-open-apps-verifier), one PC.
- 95.3% in five picks, first guess 63.6%, baseline 28.7%: app dashboard in the 19 Dec recording. This is the offline model test. The baseline is a first-guess score, so it is compared with 63.6%, not 95.3%.
- Live hit rate that day was 29.2% (14/48); not on the poster. The project video labels 95.3% as "live, in-app", which is wrong.

## Outcome
- Poster (v12, landscape) and cards done; all codes scan in software and their three targets are live.
- 2026-12-20: user approved publishing the CVs. `firebase deploy --only hosting --project zaripro-a7d6a`: `/huzaifa` and `/zarmaan` return the CV PDFs (byte-identical to `CV/`), home page unchanged.

- 2026-12-20, later: user reported the CV codes not working. Codes decoded correctly and both links returned the right PDFs, so the failure was not reproduced here; likely cause is phones/scanner apps not displaying a bare PDF (or a cached copy of the old landing page, max-age 1 h). Fix deployed: `/huzaifa` and `/zarmaan` now open an HTML page with the CV as images plus an "Open PDF" button (`Poster/source/cv_pages.py`, rewrites in `firebase.json`). Printed codes unchanged. Not yet confirmed on a phone.

## Follow-ups
- To replace a CV: change it in `CV/`, run `Poster/source/cv_pages.py`, deploy hosting; the printed codes stay valid.
- To take the CVs down after the Expo: delete `public/files/`, remove the two rewrites in `firebase.json`, deploy hosting.
- `public/files/` is git-ignored: a hosting deploy from another clone would remove the CVs from the site.
- Send sir the YouTube link and poster PDF for the project page.
- Scan a print proof with a phone.
- Nothing committed or pushed.
