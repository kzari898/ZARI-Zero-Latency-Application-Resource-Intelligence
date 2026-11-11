"""
train_model.py  —  Z.A.R.I. Prediction Model Trainer
=====================================================
Trains a Random Forest classifier on context_snapshots.csv
and exports it as a TFLite model (zari_rf.tflite).

HOW TO RUN:
    pip install pandas scikit-learn tensorflow numpy
    python scripts/train_model.py

OUTPUT:
    ZariBackend/bin/Release/net9.0-windows/win-x64/models/zari_rf.tflite

After running, restart ZariBackend.exe — it will load the real model.
"""

import os
import sys
import numpy as np
import pandas as pd
from pathlib import Path
from collections import Counter

# ── 1. Load CSV ───────────────────────────────────────────────
DOCS = Path(os.path.expandvars(r"%USERPROFILE%")) / "OneDrive" / "Documents"
CSV_PATH = DOCS / "ZARI_Data" / "context_snapshots.csv"

# Fallback if OneDrive is not used
if not CSV_PATH.exists():
    CSV_PATH = Path(os.path.expandvars(r"%USERPROFILE%")) / "Documents" / "ZARI_Data" / "context_snapshots.csv"

if not CSV_PATH.exists():
    print(f"[ERROR] CSV not found at {CSV_PATH}")
    print("  Make sure ZariBackend has been running and collecting data.")
    sys.exit(1)

# Memory-safe loading for large datasets (millions of rows)
MAX_ROWS_LOCAL = 200000
file_size_mb = CSV_PATH.stat().st_size / (1024 * 1024)
print(f"[INFO] CSV file size: {file_size_mb:.2f} MB")

if file_size_mb > 50:
    print(f"[INFO] Large dataset detected (> 50MB). Counting lines to load last {MAX_ROWS_LOCAL} rows...")
    # Fast line count
    with open(CSV_PATH, 'rb') as f:
        total_lines = sum(1 for _ in f)
    total_rows = total_lines - 1  # exclude header
    print(f"[INFO] Total rows in CSV: {total_rows}")
    
    if total_rows > MAX_ROWS_LOCAL:
        # Read header only
        header_df = pd.read_csv(CSV_PATH, nrows=0)
        # Skip rows to read only the tail
        skip_count = total_rows - MAX_ROWS_LOCAL
        df = pd.read_csv(CSV_PATH, skiprows=range(1, skip_count + 1))
        df.columns = header_df.columns
        print(f"[INFO] Memory-safe load: Loaded last {len(df)} rows (skipped {skip_count} older rows)")
    else:
        df = pd.read_csv(CSV_PATH)
        print(f"[INFO] Loaded all {len(df)} rows")
else:
    print(f"[INFO] Loading data from: {CSV_PATH}")
    df = pd.read_csv(CSV_PATH)
    print(f"[INFO] Loaded {len(df)} rows, {len(df.columns)} columns")

if len(df) < 20:
    print("[WARN] Very few rows — collect more data before training.")
    print("       Continue anyway? (Y/N)")
    if input().strip().upper() != 'Y':
        sys.exit(0)

# ── 2. Feature Engineering ────────────────────────────────────
# Match exactly the 12 features in context_vector.dart

def normalise(series, min_val, max_val):
    """Clip and normalise to [0, 1]."""
    return ((series.clip(min_val, max_val) - min_val) / (max_val - min_val)).fillna(0.0)

# WiFi signal: netsh gives % → already converted to dBm in collector
# Map dBm [-100, -30] → [0, 1]
df['wifi_signal_dbm'] = pd.to_numeric(df['wifi_signal_dbm'], errors='coerce').fillna(-100)

features = pd.DataFrame({
    'hour_norm':    normalise(df['hour_of_day'],       0,   23),   # idx 0
    'dow_norm':     normalise(df['day_of_week'],       1,    7),   # idx 1
    'is_weekend':   df['is_weekend'].fillna(0).astype(float),      # idx 2
    'wifi_conn':    df['wifi_connected'].fillna(0).astype(float),  # idx 3
    'wifi_sig':     normalise(df['wifi_signal_dbm'], -100, -30),   # idx 4
    'bt_enabled':   df['bluetooth_enabled'].fillna(0).astype(float), # idx 5
    'bt_count':     normalise(df['bluetooth_device_count'], 0, 10),# idx 6
    'battery':      normalise(df['battery_percent'],   0,  100),   # idx 7
    'charging':     df['is_charging'].fillna(0).astype(float),     # idx 8
    'temp_norm':    normalise(pd.to_numeric(df['cpu_temperature_c'], errors='coerce').fillna(35), 20, 100), # idx 9
    'ram_norm':     normalise(df['ram_usage_percent'], 0,  100),   # idx 10
    'app_count_n':  normalise(df['foreground_app_count'], 0, 50),  # idx 11
})

X = features.values.astype(np.float32)
print(f"[INFO] Feature matrix shape: {X.shape}")

# ── 3. Build Labels ───────────────────────────────────────────
# Extract the MOST FREQUENT app from each row's foreground_apps
# This is what the model learns to predict

def extract_primary_app(apps_str):
    """Get the first non-system app from the pipe-separated list."""
    SYSTEM = {
        'idle', 'system', 'registry', 'smss',
        'secure system', 'lsaiso', 'memory compression',
        'conhost', 'svchost', 'dwm', 'program manager',
        'windows input experience', 'textinputhost', 'applicationframehost',
        'searchhost', 'settingssynchost', 'runtimebroker',
    }
    ALIASES = {
        'studio64': 'android studio',
        'studio': 'android studio',
        'androidstudio': 'android studio',
        'android_studio': 'android studio',
        'msedge': 'edge',
        'code': 'vs code',
        'msedgewebview2': 'edge webview',
        'msedgewebview': 'edge webview',
        'webview2': 'edge webview',
        'microsoftedgewebview2': 'edge webview',
        'obs64': 'obs studio',
        'obs32': 'obs studio',
        'obs': 'obs studio',
        'winword': 'word',
        'powerpnt': 'powerpoint',
        'sublime_text': 'sublime text',
        'sublime': 'sublime text',
        'pycharm64': 'pycharm',
        'pycharm': 'pycharm',
        'clion64': 'clion',
        'clion': 'clion',
        'webstorm64': 'webstorm',
        'webstorm': 'webstorm',
        'unity': 'unity editor',
        'unrealeditor': 'unreal editor',
        'epicgameslauncher': 'epic games',
        'explorer': 'file explorer',
        'taskmgr': 'task manager',
    }
    if pd.isna(apps_str) or not str(apps_str).strip():
        return 'unknown'
    apps = [a.strip().lower() for a in str(apps_str).split('|') if a.strip()]
    for app in apps:
        clean_app = app[:-4] if app.endswith('.exe') else app
        clean_app = ALIASES.get(clean_app, clean_app)
        if clean_app not in SYSTEM:
            return clean_app
    first_app = apps[0] if apps else 'unknown'
    first_clean = first_app[:-4] if first_app.endswith('.exe') else first_app
    return ALIASES.get(first_clean, first_clean)

df['label'] = df['foreground_apps'].apply(extract_primary_app)

# Build label encoder
label_counts = Counter(df['label'])
print(f"\n[INFO] Top 10 apps in training data:")
for app, count in label_counts.most_common(10):
    print(f"       {app:40s}  {count:4d} rows")

# Keep only apps with >= 3 occurrences (others → 'other')
MIN_OCCURRENCES = 3
valid_labels = {app for app, cnt in label_counts.items() if cnt >= MIN_OCCURRENCES}
df['label'] = df['label'].apply(lambda x: x if x in valid_labels else 'other')

label_list = sorted(df['label'].unique())
label2idx  = {l: i for i, l in enumerate(label_list)}
idx2label  = {i: l for l, i in label2idx.items()}
y = df['label'].map(label2idx).values
n_classes = len(label_list)
print(f"\n[INFO] Training with {n_classes} classes: {label_list}")

# ── 4. Train Random Forest ────────────────────────────────────
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split
from sklearn.metrics import classification_report

if len(X) >= 10:
    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y if len(X) > 50 else None
    )
else:
    X_train, X_test, y_train, y_test = X, X, y, y

print(f"\n[INFO] Training RandomForest ({len(X_train)} train / {len(X_test)} test rows)...")
clf = RandomForestClassifier(
    n_estimators=100,
    max_depth=10,
    min_samples_leaf=2,
    random_state=42,
    n_jobs=-1,
)
clf.fit(X_train, y_train)

acc = clf.score(X_test, y_test)
print(f"[INFO] Test accuracy: {acc:.1%}")
if len(X_test) > 0:
    print(classification_report(y_test, clf.predict(X_test),
                                 target_names=[idx2label[i] for i in range(n_classes)],
                                 zero_division=0))

# ── 5. Export to TFLite ───────────────────────────────────────
# We wrap the RF in a TensorFlow model so it outputs the same
# Float32 probability vector that context_vector.dart expects.

print("\n[INFO] Converting to TFLite...")
import tensorflow as tf

# Build a tiny TF model that replicates RF predict_proba
# using the pre-computed leaf values baked as constants.
# For simplicity we use a Dense approximation via sklearn → tf.lite.

# Method: use tf.lite with a simple Keras model trained on RF soft labels
y_proba_train = clf.predict_proba(X_train).astype(np.float32)  # shape: (N, n_classes)

# Keras model: 12 inputs → n_classes softmax outputs
inp = tf.keras.Input(shape=(12,), name='context_input')
x   = tf.keras.layers.Dense(64, activation='relu')(inp)
x   = tf.keras.layers.Dense(32, activation='relu')(x)
out = tf.keras.layers.Dense(n_classes, activation='softmax', name='app_probs')(x)
keras_model = tf.keras.Model(inp, out)

keras_model.compile(optimizer='adam', loss='categorical_crossentropy', metrics=['accuracy'])
keras_model.fit(
    X_train, y_proba_train,
    epochs=50, batch_size=16, verbose=0,
    validation_split=0.1 if len(X_train) > 20 else 0.0
)

print("[INFO] Keras distilled model trained.")

# Convert to TFLite
converter = tf.lite.TFLiteConverter.from_keras_model(keras_model)
converter.optimizations = [tf.lite.Optimize.DEFAULT]
tflite_model = converter.convert()

# ── 6. Save the model ─────────────────────────────────────────
# Drop it where PredictionEngine.cs looks for it
SCRIPT_DIR   = Path(__file__).parent
PROJECT_ROOT = SCRIPT_DIR.parent
OUTPUT_DIR   = PROJECT_ROOT / "ZariBackend" / "bin" / "Release" / "net9.0-windows" / "win-x64" / "models"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

MODEL_PATH = OUTPUT_DIR / "zari_rf.tflite"
MODEL_PATH.write_bytes(tflite_model)

# Also save label map so PredictionEngine can decode outputs
LABEL_PATH = OUTPUT_DIR / "zari_labels.txt"
LABEL_PATH.write_text("\n".join(idx2label[i] for i in range(n_classes)))

print(f"\n[OK] Model saved to: {MODEL_PATH}")
print(f"[OK] Labels saved to: {LABEL_PATH}")
print(f"[OK] Classes: {n_classes}")
print(f"[OK] Model size: {MODEL_PATH.stat().st_size / 1024:.1f} KB")

print("""
╔══════════════════════════════════════════════════════════════╗
║  NEXT STEPS                                                  ║
║  1. Restart ZariBackend.exe                                  ║
║  2. It will print: ✅ Model loaded from models/zari_rf.tflite║
║  3. Predictions now use real ML instead of heuristics        ║
╚══════════════════════════════════════════════════════════════╝
""")

# ── 7. Automatic Cloud Synchronization ────────────────────────
import subprocess

user_id = sys.argv[1] if len(sys.argv) > 1 else ""
if not user_id:
    try:
        user_id = input("\nEnter Firebase User ID to upload model to (press Enter to skip upload): ").strip()
    except (KeyboardInterrupt, EOFError):
        user_id = ""

if user_id:
    print(f"\n[INFO] Triggering cloud sync for user: {user_id}...")
    zari_proj_path = str(PROJECT_ROOT / "ZariBackend" / "ZariBackend.csproj")
    cmd = ["dotnet", "run", "--project", zari_proj_path, "--", "--upload-model", user_id]
    # database.rules.json requires the user's Firebase ID token; the C# CLI
    # reads it from ZARI_ID_TOKEN. Without it the upload is refused.
    if not os.environ.get("ZARI_ID_TOKEN"):
        print("[WARN] ZARI_ID_TOKEN is not set; the cloud upload will be refused.")

    try:
        res = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if res.returncode == 0:
            print("[OK] Model and labels successfully uploaded to Firebase cloud storage!")
            print(res.stdout)
        else:
            print(f"[ERROR] Cloud upload failed (exit code {res.returncode}):")
            print(res.stderr)
            print(res.stdout)
    except Exception as e:
        print(f"[ERROR] Failed to run C# CLI: {e}")
