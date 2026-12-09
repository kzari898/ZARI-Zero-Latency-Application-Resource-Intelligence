---
title: What behaviour the model has learned (redo after crash)
status: done
created: 2026-12-08
updated: 2026-12-08
area: review
---
## Request
Show the behaviour the trained model has learned. The first attempt was lost when the laptop battery died
(no log was written), so the user asked for the result to be put in the logs.

## Actions
Read only, no code changed.
- Read .dev/INDEX.md, scripts/auto_retrain_service.py (features, split, forest_proba), Documents/ZARI_Data/training_status.json, model_health.json.
- Live model = Documents/ZARI_Data/models/zari_forest.json (trained 2026-12-02 00:20, 200 trees, 14 inputs, 12 apps,
  fitted on 6,608 rows, recent days weighted with a 7-day half-life).
- Scratch script (scratchpad, not kept): loaded the forest with auto_retrain_service.forest_proba, counted which inputs
  the trees split on, probed it hour by hour (Wednesday vs Saturday) with every other input at the data median,
  then changed one input at a time at 14:00 Wednesday. Compared with the real data in zari.db (8,571 labelled rows,
  2026-08-28 -> 2026-12-08; rows after 12-02 are newer than the model).

## Outcome

### Apps the model knows (share of real data)
edge 75.9 % · android studio 9.7 % · vs code 5.2 % · spotify 5.2 % · microsoft teams 1.8 % · gun 0.8 % ·
free download manager 0.6 % · whatsapp 0.3 % · antigravity ide 0.2 % · task manager 0.2 % · steam 0.1 % · word 0.1 %

### Which inputs the trees use most (share of splits)
RAM % 16.7 · CPU temp (estimated) 13.0 · hour 9.9 · hour sin 9.7 · day of week 9.5 · hour cos 9.1 · battery % 8.2 ·
open-app count 6.6 · BT devices 5.2 · Wi-Fi signal 4.7 · BT on 3.0 · charging 2.2 · weekend 2.2 · Wi-Fi connected 0.0
-> Time (hour x3 + day + weekend ≈ 40 %) and machine load (RAM + CPU + open apps ≈ 36 %) drive it. Wi-Fi on/off is never used.
Note: CPU temp is an estimate from CPU load (see 2026-12-08-device-data-inventory), so it really means "how busy the CPU is".

### Learned daily pattern (top-3, typical context)
| Time | Weekday (Wed) | Weekend (Sat) | Real data, most used |
|---|---|---|---|
| 00-02 | edge ~77 %, vs code 12-17 %, spotify | edge ~80 %, android studio / vs code | edge ~76 % |
| 03-07 | edge 72-82 %, **spotify up to 23 %** | edge 54-69 %, **free download manager 18-32 %** | edge 70-82 % |
| 08 | edge 77 %, vs code 10 %, spotify 10 % | edge 53 %, **vs code 21 %**, FDM 16 % | edge 49 % |
| 09-12 | edge 88-96 % | edge 63-82 %, spotify up to 21 % | edge 54-76 % |
| 13-17 | edge ~95 % (most certain part of the day) | edge 86-93 % | edge 71-79 % |
| 18-19 | edge 78 %, **vs code 12-13 %** | edge 93 % | edge 69-78 % (busiest hours, ~600 rows/h) |
| 20-23 | edge 83-91 %, spotify / vs code | edge 97-98 % | edge 81-87 % |

Plain reading of the habits learned:
- Edge is the default app at every hour; the model is most sure of it in the weekday afternoon (13:00-17:00).
- Weekday early morning (03-07) -> Spotify is the usual second app.
- Weekday evening (18-19) and late night (00-02) -> VS Code (coding sessions).
- Weekend early morning (03-09) -> Free Download Manager (downloads left running); weekend 08:00 -> VS Code.
- Weekend evening/night -> almost only Edge.

### How context changes the guess (14:00 Wednesday, Edge 95 % at baseline)
- RAM 85 % -> Edge drops to **43 %**, Spotify 36 %, VS Code 10 % (heavy session = music + coding).
- 15 open apps -> Edge 62 %, **VS Code 19 %**, Spotify 10 %. 2 open apps -> Android Studio enters top-3.
- Battery 20 % -> Microsoft Teams enters top-3 (3 %); battery 90 % -> Edge 98 %.
- Charging, Wi-Fi on/off, Bluetooth devices: almost no effect (≤ 2 pts).
Matches the data: median RAM when VS Code is used is 56 % with 3 open apps, WhatsApp 62 % / 6 apps,
Edge 42 % / 1 app; Teams and FDM rows have low battery (58 % / 64 %); Android Studio, VS Code and FDM are mostly weekend.

### Accuracy of this model (held-out newest 7 days, from training_status.json)
Top-1 41.9 % · top-3 63.0 % · top-5 89.6 %. Hour-only baseline top-1 45.5 %. The model was installed because next-app-in-3-preloads
was 65.3 % vs 62.5 % for the older one. Weak spot: rare apps (macro-F1 0.11) because Edge is 76 % of the data.

### Desktop app (follow-up question: "will it show in the desktop app?")
The crashed session had already added a "What the model has learned" card to the Logs screen
(lib/screens/logs/logs_screen.dart, `_LearnedBehaviours`, uncommitted). It asks the app's TFLite model for the top app plus a runner-up
on weekdays and weekends at 09/14/19/23:00, using the latest snapshot's Wi-Fi, battery and RAM. `flutter analyze` on the file: no issues.
It is NOT in any built app yet: file edited 2026-12-08 13:23, exe/ZARI-Setup.exe is from 12-07 and build/.../code.exe from 12-08 10:16.
Numbers will differ a little from the forest probe above (the app uses the distilled network, and live RAM/battery).

### Windows release (user: "do the window releaser")
Ran scripts/build_windows_release.ps1 (installed engine at C:\ZARI was running; it is a separate copy so it did not block).
Output: windows-release/ZARI-windows.zip 53.9 MB (13:36) and exe/ZARI-Setup.exe 53.9 MB (13:37).
Checked: windows-release/ZARI/app/data/app.so contains "What the model has learned", so the card is in this build.

## Follow-ups
- Install exe/ZARI-Setup.exe to see the card under Behavioral logs. Not committed or pushed.
- User then sent "also make" (message cut off) - asked what they meant.

### Document (user: "also show in the document in zari data folder with the name learned behaviour")
Created Documents/ZARI_Data/Learned Behaviour.docx with python-docx from a scratchpad script (learned_doc.py, not kept in repo):
plain-words habits, app shares, input shares, 24-hour weekday/weekend top-3 vs real data, situation table, accuracy.
Verified by reading the docx back (all 4 tables + text present). It is a snapshot of the 2026-12-02 model; it does not update after retraining.

### CSV (user: "also in csv format")
Documents/ZARI_Data/Learned Behaviour.csv (77 lines, UTF-8 with BOM for Excel): columns Section, Column 1-4; same content as the docx,
each table's header row marked "(header)". The docx was locked (open in Word), so the CSV was built from the model with the same
scratchpad script (--csv flag, does not touch the docx). Values match the docx.
- Android Studio is 9.7 % of data but rarely in the top-3 at a typical context: it only shows when context looks like its sessions
  (weekend, 2 open apps). More varied usage data would help rare apps.
- If wanted for the report/defence, this can be turned into a figure (hour x app heatmap) or a small script in model_comparison/.
