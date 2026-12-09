// ============================================================
//  services/tflite_inference.dart
//  FeatureEngineeringEngine  –  converts raw context snapshots
//  into a Float32List feature vector, then runs TFLite inference.
// ============================================================

import 'dart:convert' show LineSplitter;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/context_vector.dart';

// ── Provider ─────────────────────────────────────────────────
final tfliteServiceProvider = Provider<TFLiteInferenceService>(
      (ref) => TFLiteInferenceService(),
);

// ══════════════════════════════════════════════════════════════
//  Feature Engineering Engine
// ══════════════════════════════════════════════════════════════

/// Converts a [RawContextSnapshot] into the 12-element normalised
/// [Float32List] the TFLite network was trained on.
///
/// MUST match build_features() in scripts/auto_retrain_service.py (and
/// FeatureVector.cs): same order, same clip bounds, same defaults for
/// missing values. A mismatch silently feeds the network inputs it never
/// saw in training.
///
/// Feature layout (see [ContextVector] constants for indices):
///   [0]  hourOfDay       → hour / 23
///   [1]  dayOfWeek       → weekday / 6
///   [2]  isWeekend       → 1.0 if Sat/Sun else 0.0
///   [3]  wifiConnected   → 1.0 / 0.0
///   [4]  wifiSignalNorm  → (dBm + 100) / 70  clamped [0,1], missing = -80 dBm
///   [5]  btEnabled       → 1.0 / 0.0
///   [6]  btDeviceCount   → count / 10  clamped [0,1]
///   [7]  batteryNorm     → percent / 100
///   [8]  isCharging      → 1.0 / 0.0
///   [9]  tempNorm        → (celsius - 20) / 80  clamped [0,1], missing = 45 °C
///   [10] ramUsageNorm    → percent / 100
///   [11] activeAppNorm   → count / 50  clamped [0,1]
class FeatureEngineeringEngine {
  static const int featureCount = 12;

  ContextVector engineer(RawContextSnapshot raw) {
    final features = Float32List(featureCount);

    // [0] hour of day
    features[ContextVector.kHourOfDay] =
        raw.capturedAt.hour / 23.0;

    // [1] day of week (Mon=1, Sun=7 → [0,1])
    features[ContextVector.kDayOfWeek] =
        (raw.capturedAt.weekday - 1) / 6.0;

    // [2] weekend flag
    final isWeekend = raw.capturedAt.weekday >= 6;
    features[ContextVector.kIsWeekend] = isWeekend ? 1.0 : 0.0;

    // [3] wifi connected
    features[ContextVector.kWifiConnected] =
    raw.wifiConnected ? 1.0 : 0.0;

    // [4] wifi signal (-100 dBm = 0, -30 dBm = 1); missing -> -80 like training
    final signalDbm = raw.wifiSignalDbm ?? -80;
    features[ContextVector.kWifiSignalNorm] =
        ((signalDbm + 100) / 70.0).clamp(0.0, 1.0);

    // [5] bluetooth enabled
    features[ContextVector.kBtEnabled] =
    raw.bluetoothEnabled ? 1.0 : 0.0;

    // [6] bluetooth device count
    features[ContextVector.kBtDeviceCount] =
        (raw.bluetoothConnectedDevices / 10.0).clamp(0.0, 1.0);

    // [7] battery
    features[ContextVector.kBatteryNorm] =
        (raw.batteryPercent / 100.0).clamp(0.0, 1.0);

    // [8] is charging
    features[ContextVector.kIsCharging] = raw.isCharging ? 1.0 : 0.0;

    // [9] temperature: normalise(cpu_temperature_c, 20, 100), missing -> 45
    final temp = raw.temperatureCelsius ?? 45.0;
    features[ContextVector.kTempNorm] = ((temp - 20.0) / 80.0).clamp(0.0, 1.0);

    // [10] RAM usage
    features[ContextVector.kRamUsageNorm] =
        (raw.ramUsagePercent / 100.0).clamp(0.0, 1.0);

    // [11] active app count
    features[ContextVector.kActiveAppNorm] =
        (raw.activeAppCount / 50.0).clamp(0.0, 1.0);

    return ContextVector(
      features: features,
      engineeredAt: DateTime.now(),
      vectorId: const Uuid().v4(),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  TFLite Inference Service
// ══════════════════════════════════════════════════════════════

class TFLiteInferenceService {
  static const String _modelPath  = 'assets/models/zari_rf.tflite';
  static const String _labelsPath = 'assets/models/zari_labels.txt';
  static const double _preloadThreshold = 0.85;

  Interpreter? _interpreter;
  List<String>  _appLabels = [];

  final FeatureEngineeringEngine _featureEngine = FeatureEngineeringEngine();

  bool get isLoaded => _interpreter != null;
  List<String> get appLabels => _appLabels;

  static Future<Directory> _dataDirectory() async {
    Directory dir;
    if (Platform.isWindows) {
      String docsPath;
      try {
        final result = await Process.run(
          'powershell',
          ['-NoProfile', '-Command',
           "[System.Environment]::GetFolderPath('MyDocuments')"],
          runInShell: true,
        );
        docsPath = (result.stdout as String).trim();
        if (docsPath.isEmpty) throw Exception('empty');
      } catch (_) {
        final fallback = await getApplicationDocumentsDirectory();
        docsPath = fallback.path;
      }
      dir = Directory('$docsPath${Platform.pathSeparator}ZARI_Data');
    } else {
      final docs = await getApplicationDocumentsDirectory();
      dir = Directory('${docs.path}${Platform.pathSeparator}ZARI_Data');
    }
    return dir;
  }

  Future<File> get _customModelFile async {
    final dir = await _dataDirectory();
    return File('${dir.path}${Platform.pathSeparator}models${Platform.pathSeparator}zari_rf.tflite');
  }

  Future<File> get _customLabelsFile async {
    final dir = await _dataDirectory();
    return File('${dir.path}${Platform.pathSeparator}models${Platform.pathSeparator}zari_labels.txt');
  }

  // ── Init ───────────────────────────────────────────────────
  bool _loadFailed = false;

  Future<void> loadModel({List<String> appLabels = const []}) async {
    if (_loadFailed) return; // native library unavailable; don't retry
    try {
      final modelFile = await _customModelFile;
      final labelsFile = await _customLabelsFile;

      if (await modelFile.exists() && await labelsFile.exists()) {
        debugPrint('[TFLite] Loading custom model from local directory: ${modelFile.path}');
        _interpreter = Interpreter.fromFile(
          modelFile,
          options: InterpreterOptions()..threads = 2,
        );
        if (appLabels.isNotEmpty) {
          _appLabels = appLabels;
        } else {
          _appLabels = parseLabels(await labelsFile.readAsString());
        }
        debugPrint('[TFLite] Custom model loaded. Labels: $_appLabels');
      } else if (Platform.isWindows) {
        // No model trained on this user's data yet: predict nothing (the bundled
        // model holds someone else's habits). Not cached as a failure, so the
        // model loads on the next call once training has written it.
        debugPrint('[TFLite] No personal model in ${modelFile.parent.path} yet.');
        return;
      } else {
        debugPrint('[TFLite] Custom model not found. Loading bundled asset model.');
        _interpreter = await Interpreter.fromAsset(
          _modelPath,
          options: InterpreterOptions()..threads = 2,
        );
        // The bundled model ships with its own label file; never guess names.
        _appLabels = appLabels.isNotEmpty
            ? appLabels
            : parseLabels(await rootBundle.loadString(_labelsPath));
        debugPrint('[TFLite] Bundled model loaded. Labels: $_appLabels');
      }
      final outputs = _interpreter!.getOutputTensors().first.shape.last;
      if (outputs != _appLabels.length) {
        throw StateError('Model has $outputs outputs but ${_appLabels.length} labels');
      }
      debugPrint('[TFLite] Model loaded. Input: '
          '${_interpreter!.getInputTensors().first.shape}');
    } catch (e) {
      // Includes ArgumentError from a missing libtensorflowlite_c-win.dll.
      _interpreter = null;
      _loadFailed = true;
      debugPrint('[TFLite] Load failed (using fallback predictor): $e');
    }
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }

  // ── Run inference ─────────────────────────────────────────
  InferencePrediction? predict(RawContextSnapshot rawContext) {
    if (_interpreter == null) {
      debugPrint('[TFLite] Model not loaded.');
      return null;
    }

    // 1. Feature engineering
    final vector = _featureEngine.engineer(rawContext);

    // 2. Prepare tensors
    //    Input shape:  [1, 12]  (batch size 1, 12 features)
    //    Output shape: [1, N]   (N = number of app classes)
    final input  = [vector.features.toList()];
    final output = List.generate(
      1, (_) => List.filled(_appLabels.length, 0.0),
    );

    // 3. Run model
    _interpreter!.run(input, output);

    // 4. Post-process. The network's last layer is already softmax, so its
    //    outputs ARE probabilities. (Applying softmax again flattened them:
    //    with 11 apps the top score could never exceed ~21%, so the 85%
    //    preload threshold was unreachable.)
    final probs   = toProbabilities(output[0]);
    final indexed = List.generate(probs.length, (i) => (i, probs[i]));
    indexed.sort((a, b) => b.$2.compareTo(a.$2));

    // Every app is returned, best first: the caller removes apps that are
    // already open and still needs enough candidates to fill its slots.
    final topK = indexed
        .map((e) => AppProbability(
      appName: e.$1 < _appLabels.length
          ? _appLabels[e.$1]
          : 'App ${e.$1}',
      probability: e.$2,
    ))
        .toList();

    final best       = topK.first;
    final confidence = best.probability;

    return InferencePrediction(
      predictedAppName: best.appName,
      confidenceScore: confidence,
      shouldPreload: confidence >= _preloadThreshold,
      topK: topK,
      predictedAt: DateTime.now(),
    );
  }

  // ── Helpers ────────────────────────────────────────────────

  /// One label per line, blank lines ignored (format of zari_labels.txt).
  static List<String> parseLabels(String text) => const LineSplitter()
      .convert(text)
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  /// The model already outputs softmax probabilities; this only guards
  /// against an older logits-output model (values outside [0,1] or not
  /// summing to 1), which still gets a single softmax.
  @visibleForTesting
  static List<double> toProbabilities(List<double> out) {
    final sum = out.fold<double>(0, (a, b) => a + b);
    final isProb = out.every((v) => v >= 0 && v <= 1) && (sum - 1).abs() < 1e-3;
    if (isProb) return out;
    final maxVal = out.reduce(math.max);
    final exps   = out.map((x) => math.exp(x - maxVal)).toList();
    final total  = exps.reduce((a, b) => a + b);
    return exps.map((e) => e / total).toList();
  }
}