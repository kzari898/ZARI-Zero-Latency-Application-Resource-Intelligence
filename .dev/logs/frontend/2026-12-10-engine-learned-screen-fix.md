---
title: Engine learned screen always said "nothing learned" (no TFLite DLL on Windows)
status: done
created: 2026-12-10
updated: 2026-12-10
area: frontend
---
## Request
"why the engine earned button only shows no data learned"

## Actions
- Checked Documents\ZARI_Data\models: forest, labels, TFLite (12 in / 14 out) all present and valid.
- Root cause: the screen used the in-app TFLite model; tflite_flutter on Windows needs
  blobs\libtensorflowlite_c-win.dll next to the exe, which the build never ships -> loadModel fails -> "nothing learned".
- New ZariBackend/LearnedHabits.cs: the engine asks its own forest (with the last 2 apps when the forest uses them)
  for the top 2 apps at 6 times x weekday/weekend and writes Documents\ZARI_Data\learned.json (temp + rename),
  for each new model and hourly (Program.cs).
- lib/screens/logs/engine_learned_screen.dart reads learned.json (no TFLite); shows an "Inputs" fact and the last apps used.
- Test: ForestModelTests.Learned_habits_list_the_expected_app_for_each_time_of_day (LearnedHabits.cs linked in test csproj).
- dotnet test 104 passed; engine build OK; flutter analyze on the screen: no issues. Rebuilt exe/ZARI-Setup.exe (04:58).

## Outcome
Fixed in code and in the 04:58 installer; needs that installer run to show up (installed engine is the 04:37 build).

## Follow-ups
- The Feature inference screen also uses the in-app TFLite model, so on Windows it always shows "Still learning your habits".
  Fix: ship libtensorflowlite_c-win.dll in blobs\, or read the engine's prediction from engine_status.json.
