---
title: Where the RF, neural network, dashboard and screen code lives
status: done
created: 2026-12-06
updated: 2026-12-06
area: docs
---
## Request
User asked where the code is for the random forest, the neural network, the dashboard and the other screens.

## Actions
- Read .dev/INDEX.md.
- Listed lib/**/*.dart, ZariBackend/*.cs, scripts/ and model_comparison/ Python files.
- Grepped for RandomForest / MLP / tflite to find the model code.
- No code changed.

## Outcome
Gave the user a file map: training in scripts/auto_retrain_service.py (RF + Keras distillation to zari_rf.tflite),
C# runtime in ZariBackend/ForestModel.cs, MlpModel.cs, PredictionEngine.cs, Flutter TFLite in lib/services/tflite_inference.dart,
screens in lib/screens/*, routes in lib/core/router/app_router.dart.

Follow-up question "location of both models": model files are zari_forest.json (RF) and zari_mlp.json (NN),
plus zari_rf.tflite (Flutter) and zari_weights.json. Engine loads <exe dir>/models/ (PredictionEngine.cs:61-62);
retrain writes ZariBackend/bin/Release/net9.0-windows/win-x64/models/ and copies to assets/models, Documents/ZARI_Data/models, C:/ZARI/models
(auto_retrain_service.py:96, 1113-1115).
Follow-up "code for mlp and rf": gave line-level map (RF_PARAMS :592, distil_network :789, train_and_distil :850,
forest_to_dict :963, mlp_to_dict :1019; ForestModel.PredictProba :61, MlpModel.PredictProba :68, PredictionEngine :166/:170).

## Follow-ups
None.
