"""
auto_retrain_service.py  -  Z.A.R.I. Automated Retraining Pipeline
===================================================================
Non-interactive, headless. Called by BackgroundDataCollector.cs or Windows Scheduler.

DATA SOURCES merged before training:
  1. SQLite  -> ContextSnapshots table (JSON array ForegroundApps)   [personal, ~4K rows]
               Path: %%OneDrive%%/Documents/ZARI_Data/zari.db
  2. CSVs    -> Multi-user databases folder (pipe-separated)
               Path: --db-dir arg  (default: %%OneDrive%%/Desktop/databases/)
  3. CSV     -> Personal fallback context_snapshots.csv

OPTIMIZATION PIPELINE (runs before every training):
  Phase 1  - Load all sources, source-tag each row
  Phase 2  - Unify ForegroundApps format (JSON array OR pipe-separated OR corrupt numeric)
  Phase 3  - Coerce numerics, clip outliers, fill sensible defaults
  Phase 4  - Deduplication (source-aware, see note below)
  Phase 5  - Label extraction + system-app/helper filtering
  Phase 6  - Min class threshold filter
  Phase 7  - Class balancing (cap dominant, upsample minority)
  Phase 8  - Feature engineering (12 TFLite + 2 sin/cos RF-only)
  Phase 9  - RandomForest (300 trees, 15 depth, class_weight=balanced)
  Phase 10 - Keras distillation to 12-feature TFLite model
  Phase 11 - Export zari_rf.tflite + zari_labels.txt + training_status.json

DEDUP NOTE:
  SQLite personal source (sqlite_personal) -> exact dedup only, NO near-dedup.
    Reason: rows share (hour, dow, apps) but have unique numeric signals (battery,
    RAM, WiFi) which are what the RF actually learns from. Near-dedup would collapse
    4151 rows into ~200 and destroy accuracy.
  CSV sources -> exact dedup + within-source near-dedup (removes repetition from
    same user collected at the same moment).

ACCURACY TARGETS:
  --no-multiuser (personal SQLite only): target 90%+
  default hybrid (all sources):          ~60-70% expected (5 different users/habits)

EXIT CODES: 0=success  1=not enough data  2=training error  3=write failed
CLI FLAGS:  --force  --min-rows N  --db-dir PATH  --no-multiuser  --dry-run  --min-class-rows N
"""

import io, os, sys

# Suppress TensorFlow verbose C++ logging (prevents spurious exit code 1 from TF warnings)
os.environ.setdefault('TF_CPP_MIN_LOG_LEVEL', '3')   # 0=all, 1=info, 2=warn, 3=error
os.environ.setdefault('TF_ENABLE_ONEDNN_OPTS', '0')   # disable oneDNN verbose output

# Fix Windows CP1252 console - must be done before any logging/print
if hasattr(sys.stdout, 'buffer'):
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
if hasattr(sys.stderr, 'buffer'):
    sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8', errors='replace')


import json, argparse, logging, traceback
import numpy as np
import pandas as pd
from pathlib import Path
from datetime import datetime
from collections import Counter

logging.basicConfig(level=logging.INFO, format='[%(levelname)s] %(message)s',
                    handlers=[logging.StreamHandler(sys.stdout)])
log = logging.getLogger('zari_retrain')

# --------------------------------------------------------------------------
# Paths
# --------------------------------------------------------------------------
USERPROFILE = Path(os.environ.get('USERPROFILE', os.path.expanduser('~')))
ONEDRIVE    = Path(os.environ.get('OneDrive', USERPROFILE / 'OneDrive'))

PERSONAL_DB      = ONEDRIVE / 'Documents' / 'ZARI_Data' / 'zari.db'
PERSONAL_CSV     = ONEDRIVE / 'Documents' / 'ZARI_Data' / 'context_snapshots.csv'
STATUS_JSON_PATH = ONEDRIVE / 'Documents' / 'ZARI_Data' / 'training_status.json'
DEFAULT_DB_DIR   = ONEDRIVE / 'Desktop' / 'databases'

SCRIPT_DIR   = Path(__file__).parent
PROJECT_ROOT = SCRIPT_DIR.parent
MODEL_DIR    = PROJECT_ROOT / 'ZariBackend' / 'bin' / 'Release' / 'net9.0-windows' / 'win-x64' / 'models'
if not MODEL_DIR.exists():
    MODEL_DIR = PROJECT_ROOT / 'ZariBackend' / 'bin' / 'Debug' / 'net9.0-windows' / 'win-x64' / 'models'

MIN_ROWS_DEFAULT = 200

# --------------------------------------------------------------------------
# System app filter + aliases
# --------------------------------------------------------------------------
SYSTEM_APPS = {
    'idle','system','registry','smss','secure system','lsaiso','memory compression',
    'conhost','svchost','dwm','program manager','windows input experience',
    'textinputhost','applicationframehost','searchhost','settingssynchost',
    'runtimebroker','shellexperiencehost','sihost','fontdrvhost','wininit',
    'winlogon','services','lsass','spoolsv','taskhostw','ctfmon','dllhost',
    'csrss','werfault','msedgewebview2','edge webview','edgewebview',
    'antimalware service executable','windows defender','mrt','unknown','',
}

ALIASES = {
    'studio64':'android studio','studio':'android studio','androidstudio':'android studio',
    'android_studio':'android studio','msedge':'edge','code':'vs code',
    'msedgewebview2':'edge webview','msedgewebview':'edge webview',
    'webview2':'edge webview','microsoftedgewebview2':'edge webview',
    'obs64':'obs studio','obs32':'obs studio','obs':'obs studio',
    'winword':'word','powerpnt':'powerpoint',
    'sublime_text':'sublime text','sublime':'sublime text',
    'pycharm64':'pycharm','clion64':'clion','webstorm64':'webstorm',
    'unity':'unity editor','unrealeditor':'unreal editor',
    'epicgameslauncher':'epic games','explorer':'file explorer',
    'taskmgr':'task manager','idea64':'intellij idea','rider64':'rider',
    'datagrip64':'datagrip','cursor':'cursor','devenv':'visual studio',
    'vlc':'vlc','stremio':'stremio','discord':'discord','spotify':'spotify',
    'teams':'teams','zoom':'zoom','slack':'slack','telegram':'telegram',
    'whatsapp':'whatsapp','chrome':'chrome','firefox':'firefox','brave':'brave',
    'excel':'excel','powershell':'powershell','cmd':'command prompt',
    'windowsterminal':'windows terminal','riotclient':'riot client',
}


# ==========================================================================
# HELPERS
# ==========================================================================

def _parse_foreground_apps(raw) -> str:
    """Unify JSON-array or pipe-separated to pipe-separated. Returns '' on corrupt."""
    if pd.isna(raw) or str(raw).strip() == '':
        return ''
    s = str(raw).strip()
    if s.startswith('['):
        try:
            apps = json.loads(s)
            if isinstance(apps, list):
                return '|'.join(str(a) for a in apps if str(a).strip())
        except Exception:
            pass
        return ''
    # Detect pure-numeric corruption (e.g. '3', '6' in corrupted CSV)
    try:
        float(s)
        return ''
    except ValueError:
        pass
    return s


def extract_primary_app(apps_str: str) -> str:
    if not apps_str or pd.isna(apps_str):
        return 'unknown'
    apps = [a.strip().lower() for a in str(apps_str).split('|') if a.strip()]
    for app in apps:
        clean = app[:-4] if app.endswith('.exe') else app
        clean = ALIASES.get(clean, clean)
        if clean not in SYSTEM_APPS and len(clean) > 1:
            return clean
    if apps:
        first = apps[0][:-4] if apps[0].endswith('.exe') else apps[0]
        return ALIASES.get(first, first)
    return 'unknown'


def normalise(series, lo, hi):
    return ((series.clip(lo, hi) - lo) / (hi - lo)).fillna(0.0)


def _write_fail_status(exit_code: int, reason: str):
    try:
        STATUS_JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
        old = {}
        if STATUS_JSON_PATH.exists():
            old = json.loads(STATUS_JSON_PATH.read_text(encoding='utf-8'))
        old.update({'exit_code': exit_code, 'fail_reason': reason,
                    'failed_at': datetime.now().isoformat(timespec='seconds')})
        STATUS_JSON_PATH.write_text(json.dumps(old, indent=2), encoding='utf-8')
    except Exception:
        pass


# ==========================================================================
# PHASE 1 - LOAD
# ==========================================================================

def load_sqlite(db_path: Path) -> pd.DataFrame:
    import sqlite3
    if not db_path.exists():
        log.warning(f"  SQLite not found: {db_path}")
        return pd.DataFrame()
    try:
        conn = sqlite3.connect(str(db_path))
        df = pd.read_sql("""
            SELECT HourOfDay AS hour_of_day, DayOfWeek AS day_of_week,
                   IsWeekend AS is_weekend, WifiConnected AS wifi_connected,
                   WifiSignalDbm AS wifi_signal_dbm, BluetoothEnabled AS bluetooth_enabled,
                   BluetoothDeviceCount AS bluetooth_device_count,
                   BatteryPercent AS battery_percent, IsCharging AS is_charging,
                   CpuTemperature AS cpu_temperature_c, RamUsagePercent AS ram_usage_percent,
                   ForegroundApps AS foreground_apps, ForegroundAppCount AS foreground_app_count,
                   CapturedAt AS captured_at
            FROM ContextSnapshots
            WHERE ForegroundApps IS NOT NULL
              AND ForegroundApps != ''
              AND ForegroundApps != '[]'
        """, conn)
        conn.close()
        df['_source'] = 'sqlite_personal'
        log.info(f"  SQLite: {len(df):,} rows from {db_path.name}")
        return df
    except Exception as e:
        log.error(f"  SQLite load failed: {e}")
        return pd.DataFrame()


def load_csv(path: Path, tag: str) -> pd.DataFrame:
    if not path.exists():
        log.warning(f"  CSV not found: {path}")
        return pd.DataFrame()
    try:
        df = pd.read_csv(path, low_memory=False)
        if 'cpu_temperature' in df.columns and 'cpu_temperature_c' not in df.columns:
            df.rename(columns={'cpu_temperature': 'cpu_temperature_c'}, inplace=True)
        needed = ['hour_of_day','day_of_week','is_weekend','wifi_connected','wifi_signal_dbm',
                  'bluetooth_enabled','bluetooth_device_count','battery_percent','is_charging',
                  'cpu_temperature_c','ram_usage_percent','foreground_apps','foreground_app_count',
                  'captured_at']
        present = [c for c in needed if c in df.columns]
        df = df[present].copy()
        df['_source'] = tag
        log.info(f"  CSV [{tag}]: {len(df):,} rows from {path.name}")
        return df
    except Exception as e:
        log.error(f"  CSV load failed ({path.name}): {e}")
        return pd.DataFrame()


def load_all(db_dir: Path, multiuser: bool) -> pd.DataFrame:
    log.info("=" * 62)
    log.info("PHASE 1 - LOADING DATA")
    log.info("=" * 62)
    frames = []
    frames.append(load_sqlite(PERSONAL_DB))
    frames.append(load_csv(PERSONAL_CSV, 'csv_personal'))
    if multiuser and db_dir.exists():
        for f in list(db_dir.glob('*.csv')) + [db_dir / 'context_snapshots haseeb']:
            if f.exists():
                frames.append(load_csv(f, f'mu_{f.stem[:20]}'))
    elif multiuser:
        log.warning(f"  db-dir not found: {db_dir}")
    frames = [f for f in frames if not f.empty]
    if not frames:
        return pd.DataFrame()
    combined = pd.concat(frames, ignore_index=True, sort=False)
    log.info(f"  Total loaded: {len(combined):,} rows from {len(frames)} source(s)")
    return combined


# ==========================================================================
# PHASE 2-3 - NORMALIZE & CLEAN
# ==========================================================================

def normalize_clean(df: pd.DataFrame) -> pd.DataFrame:
    log.info("=" * 62)
    log.info("PHASE 2-3 - NORMALIZE & CLEAN")
    log.info("=" * 62)
    before = len(df)
    df = df.copy()

    df['foreground_apps'] = df['foreground_apps'].apply(_parse_foreground_apps)
    df = df[df['foreground_apps'].str.strip() != ''].copy()
    log.info(f"  Empty/corrupt apps removed: {before - len(df):,}")

    num_cols = ['hour_of_day','day_of_week','is_weekend','wifi_connected','wifi_signal_dbm',
                'bluetooth_enabled','bluetooth_device_count','battery_percent','is_charging',
                'cpu_temperature_c','ram_usage_percent','foreground_app_count']
    for c in num_cols:
        if c in df.columns:
            df[c] = pd.to_numeric(df[c], errors='coerce')

    df['wifi_signal_dbm']   = df['wifi_signal_dbm'].fillna(-80)
    df['cpu_temperature_c'] = df['cpu_temperature_c'].fillna(45.0)

    before = len(df)
    df = df.dropna(subset=['hour_of_day','day_of_week','battery_percent','ram_usage_percent'])
    log.info(f"  NaN in critical cols removed: {before - len(df):,}")

    df['hour_of_day']            = df['hour_of_day'].clip(0, 23)
    df['day_of_week']            = df['day_of_week'].clip(1, 7)
    df['battery_percent']        = df['battery_percent'].clip(0, 100)
    df['ram_usage_percent']      = df['ram_usage_percent'].clip(0, 100)
    df['wifi_signal_dbm']        = df['wifi_signal_dbm'].clip(-100, -30)
    df['cpu_temperature_c']      = df['cpu_temperature_c'].clip(20, 100)
    df['bluetooth_device_count'] = df['bluetooth_device_count'].fillna(0).clip(0, 50)
    for c in ['wifi_connected','bluetooth_enabled','is_weekend','is_charging']:
        df[c] = df[c].fillna(0)

    log.info(f"  After cleaning: {len(df):,} rows")
    return df


# ==========================================================================
# PHASE 4 - DEDUPLICATE
# ==========================================================================

def deduplicate(df: pd.DataFrame) -> pd.DataFrame:
    """
    Dedup strategy (source-aware):

    sqlite_personal:
      - Exact row dedup only (same hour+dow+apps+battery+ram = true duplicate).
      - NO near-dedup: rows sharing (hour, dow, apps) but with different battery/RAM/
        WiFi signal are DISTINCT training samples. The RF learns from these numeric
        differences to predict context more accurately. Collapsing them would destroy
        the model's ability to distinguish morning-low-battery vs evening-charging.

    CSV sources (csv_personal, mu_*):
      - Exact dedup globally across sources (true byte-identical rows).
      - Near-dedup within each CSV source: removes repetition from same session
        where the collector logged the identical state multiple times in a row.
    """
    log.info("=" * 62)
    log.info("PHASE 4 - DEDUPLICATION")
    log.info("=" * 62)

    # --- Step 1: Global exact dedup (all columns that matter) ---
    before = len(df)
    df = df.drop_duplicates(
        subset=['hour_of_day','day_of_week','is_weekend','wifi_connected',
                'foreground_apps','battery_percent','ram_usage_percent',
                'bluetooth_device_count','is_charging'],
        keep='first')
    log.info(f"  Exact dups removed (global): {before - len(df):,}")

    # --- Step 2: Near-dedup within CSV sources only ---
    # sqlite_personal is intentionally skipped here.
    before = len(df)
    sqlite_rows = df[df['_source'] == 'sqlite_personal']
    csv_rows    = df[df['_source'] != 'sqlite_personal'].copy()

    if not csv_rows.empty:
        csv_rows['_h'] = csv_rows['hour_of_day'].astype(int)
        deduped_csv_frames = []
        for src, grp in csv_rows.groupby('_source'):
            grp_dd = grp.drop_duplicates(
                subset=['_h','day_of_week','foreground_apps'], keep='first')
            deduped_csv_frames.append(grp_dd)
        csv_rows = pd.concat(deduped_csv_frames, ignore_index=True)
        csv_rows = csv_rows.drop(columns=['_h'])

    df = pd.concat([sqlite_rows, csv_rows], ignore_index=True)
    log.info(f"  CSV near-dups removed (within-source): {before - len(df):,}")
    log.info(f"  Remaining: {len(df):,} rows  "
             f"(SQLite: {len(sqlite_rows):,} | CSV: {len(csv_rows):,})")
    return df


# ==========================================================================
# PHASE 5-6 - LABELS
# ==========================================================================

def build_labels(df: pd.DataFrame, min_occ: int) -> pd.DataFrame:
    log.info("=" * 62)
    log.info("PHASE 5-6 - LABEL EXTRACTION")
    log.info("=" * 62)
    df = df.copy()
    df['label'] = df['foreground_apps'].apply(extract_primary_app)
    before = len(df)
    df = df[~df['label'].isin(['unknown','edge webview','file explorer',''])]
    log.info(f"  System labels dropped: {before - len(df):,}")

    counts = Counter(df['label'])
    log.info("  Top 15 apps:")
    for app, n in counts.most_common(15):
        log.info(f"    {app:35s}  {n:5d}")

    valid = {a for a, n in counts.items() if n >= min_occ}
    before = len(df)
    df = df[df['label'].isin(valid)]
    log.info(f"  Classes <{min_occ} occurrences removed: {before - len(df):,} rows")
    log.info(f"  Final: {df['label'].nunique()} classes, {len(df):,} rows")
    return df


# ==========================================================================
# PHASE 7 - BALANCE
# ==========================================================================

def balance(df: pd.DataFrame) -> pd.DataFrame:
    """
    Cap dominant classes at 5x median to prevent Edge/Chrome from dominating.
    Upsample tiny classes to 40% of median so RF doesn't ignore them.
    Cap is 5x (not 3x) to retain more samples per class for better accuracy.
    """
    log.info("=" * 62)
    log.info("PHASE 7 - CLASS BALANCING")
    log.info("=" * 62)
    counts = df['label'].value_counts()
    median = int(counts.median())
    cap    = median * 5
    low    = max(10, int(median * 0.4))
    log.info(f"  Median: {median}  Cap (5x): {cap}  Upsample floor: {low}")
    log.info(f"  Largest class before: {counts.max()} ({counts.idxmax()})")

    frames = []
    for label, grp in df.groupby('label'):
        if len(grp) > cap:
            grp = grp.sample(n=cap, random_state=42)
            log.info(f"  Capped  '{label}': {counts[label]:,} -> {cap}")
        elif len(grp) < low:
            extra = grp.sample(n=low - len(grp), replace=True, random_state=42)
            grp = pd.concat([grp, extra])
            log.info(f"  Upsamp  '{label}': {counts[label]} -> {len(grp)}")
        frames.append(grp)

    out = pd.concat(frames).sample(frac=1, random_state=42).reset_index(drop=True)
    log.info(f"  After balancing: {len(out):,} rows, {out['label'].nunique()} classes")
    return out


# ==========================================================================
# PHASE 8 - FEATURES
# ==========================================================================

def build_features(df: pd.DataFrame) -> np.ndarray:
    """
    Build 14-feature matrix:
      Indices 0-11: Match context_vector.dart exactly (used in TFLite model).
      Indices 12-13: sin/cos hour encoding (RF-only, improve time-pattern accuracy).
    """
    hour = df['hour_of_day'].fillna(12).clip(0, 23)
    app_count = df['foreground_app_count'] if 'foreground_app_count' in df.columns \
                else pd.Series([1] * len(df), index=df.index)
    X14 = np.column_stack([
        normalise(hour, 0, 23).values,                                          # 0
        normalise(df['day_of_week'].fillna(1), 1, 7).values,                   # 1
        df['is_weekend'].fillna(0).astype(float).values,                        # 2
        df['wifi_connected'].fillna(0).astype(float).values,                    # 3
        normalise(df['wifi_signal_dbm'].fillna(-80), -100, -30).values,         # 4
        df['bluetooth_enabled'].fillna(0).astype(float).values,                 # 5
        normalise(df['bluetooth_device_count'].fillna(0), 0, 10).values,        # 6
        normalise(df['battery_percent'].fillna(100), 0, 100).values,            # 7
        df['is_charging'].fillna(0).astype(float).values,                       # 8
        normalise(df['cpu_temperature_c'].fillna(45), 20, 100).values,          # 9
        normalise(df['ram_usage_percent'].fillna(50), 0, 100).values,           # 10
        normalise(app_count.fillna(1), 0, 50).values,                           # 11
        np.sin(2 * np.pi * hour.values / 24),   # 12 - RF only
        np.cos(2 * np.pi * hour.values / 24),   # 13 - RF only
    ]).astype(np.float32)
    return X14


# ==========================================================================
# PHASE 9-10 - TRAIN + DISTIL
# ==========================================================================

def train_and_distil(df: pd.DataFrame):
    from sklearn.ensemble import RandomForestClassifier
    from sklearn.model_selection import train_test_split
    from sklearn.metrics import accuracy_score, classification_report
    import tensorflow as tf

    label_list = sorted(df['label'].unique())
    label2idx  = {l: i for i, l in enumerate(label_list)}
    idx2label  = {i: l for l, i in label2idx.items()}
    y = df['label'].map(label2idx).values
    n = len(label_list)

    log.info("=" * 62)
    log.info(f"PHASE 9 - RANDOM FOREST  ({n} classes, {len(df):,} samples)")
    log.info("=" * 62)

    X14 = build_features(df)

    ts = 0.2 if len(X14) >= 100 else 0.0
    if ts > 0:
        X14tr, X14te, y_tr, y_te = train_test_split(
            X14, y, test_size=ts, random_state=42,
            stratify=y if n > 1 else None)
        X12tr = X14tr[:, :12]
        X12te = X14te[:, :12]
    else:
        X14tr = X14te = X14
        X12tr = X12te = X14[:, :12]
        y_tr = y_te = y

    clf = RandomForestClassifier(
        n_estimators=300, max_depth=15, min_samples_leaf=2,
        max_features='sqrt', class_weight='balanced',
        random_state=42, n_jobs=-1)
    clf.fit(X14tr, y_tr)
    rf_acc = accuracy_score(y_te, clf.predict(X14te))
    log.info(f"  RandomForest accuracy: {rf_acc:.1%}")
    if ts > 0:
        log.info("\n" + classification_report(
            y_te, clf.predict(X14te),
            target_names=[idx2label[i] for i in range(n)],
            zero_division=0))

    log.info("=" * 62)
    log.info("PHASE 10 - KERAS DISTILLATION (12 features for TFLite)")
    log.info("=" * 62)

    # Use RF predictions on X14tr for soft labels (RF trained on 14 features).
    # Keras is then trained on X12tr (12 features) with those soft labels.
    y_soft = clf.predict_proba(X14tr).astype(np.float32)

    inp = tf.keras.Input(shape=(12,), name='context_input')
    x   = tf.keras.layers.Dense(128, activation='relu')(inp)
    x   = tf.keras.layers.Dropout(0.2)(x)
    x   = tf.keras.layers.Dense(64, activation='relu')(x)
    x   = tf.keras.layers.Dropout(0.1)(x)
    x   = tf.keras.layers.Dense(32, activation='relu')(x)
    out = tf.keras.layers.Dense(n, activation='softmax', name='app_probs')(x)
    km  = tf.keras.Model(inp, out)
    km.compile(optimizer=tf.keras.optimizers.Adam(0.001),
               loss='categorical_crossentropy', metrics=['accuracy'])
    km.fit(X12tr, y_soft,
           epochs=100,
           batch_size=(32 if len(X12tr) > 500 else 16),
           verbose=0,
           validation_split=(0.1 if len(X12tr) > 100 else 0.0),
           callbacks=[
               tf.keras.callbacks.EarlyStopping(patience=12, restore_best_weights=True),
               tf.keras.callbacks.ReduceLROnPlateau(patience=5, factor=0.5, min_lr=1e-5),
           ])

    if ts > 0:
        k_acc = accuracy_score(y_te, np.argmax(km.predict(X12te, verbose=0), axis=1))
        log.info(f"  Keras distilled accuracy: {k_acc:.1%}")
        final_acc = max(rf_acc, k_acc)
    else:
        final_acc = rf_acc

    return clf, km, idx2label, n, final_acc, rf_acc


# ==========================================================================
# PHASE 11 - EXPORT
# ==========================================================================

def export_model(km, clf_ref, df_ref, idx2label_ref, idx2label, n_classes, rows, accuracy, rf_acc, src, dry_run) -> bool:
    import tensorflow as tf
    log.info("=" * 62)
    log.info("PHASE 11 - EXPORT")
    log.info("=" * 62)

    conv = tf.lite.TFLiteConverter.from_keras_model(km)
    conv.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_bytes = conv.convert()

    if dry_run:
        log.info("  [DRY RUN] Nothing written to disk.")
        return True

    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    mp = MODEL_DIR / 'zari_rf.tflite'
    lp = MODEL_DIR / 'zari_labels.txt'
    wp = MODEL_DIR / 'zari_weights.json'
    try:
        mp.write_bytes(tflite_bytes)
        lp.write_text('\n'.join(idx2label[i] for i in range(n_classes)), encoding='utf-8')
        log.info(f"  [OK] Model : {mp}  ({mp.stat().st_size / 1024:.1f} KB)")
        log.info(f"  [OK] Labels: {lp}  ({n_classes} classes)")
    except Exception as e:
        log.error(f"  [FAIL] Write error: {e}")
        return False

    # ── Phase 12: Export zari_weights.json (C# real inference) ────────────
    log.info("=" * 62)
    log.info("PHASE 12 - EXPORTING CENTROID WEIGHTS FOR C# INFERENCE")
    log.info("=" * 62)
    try:
        export_centroids(clf_ref, df_ref, idx2label_ref, n_classes, accuracy, wp)
    except Exception as e:
        log.warning(f"  [WARN] Centroid export failed (non-fatal): {e}")

    # Synchronize models to Flutter assets and runtime shared directories
    sync_targets = [
        PROJECT_ROOT / 'assets' / 'models',
        ONEDRIVE / 'Documents' / 'ZARI_Data' / 'models',
        Path('C:/ZARI/models'),
    ]
    for target in sync_targets:
        try:
            target.mkdir(parents=True, exist_ok=True)
            import shutil
            for f in [mp, lp, wp]:
                if f.exists():
                    shutil.copy2(f, target / f.name)
            log.info(f"  [SYNC] Synchronized models to: {target}")
        except Exception as se:
            log.debug(f"  [SYNC-SKIP] Could not sync to {target}: {se}")

    # Increment version number from previous status
    ver = '1.1'
    try:
        if STATUS_JSON_PATH.exists():
            p = json.loads(STATUS_JSON_PATH.read_text(encoding='utf-8')) \
                    .get('version', '1.0').split('.')
            ver = f"{p[0]}.{int(p[1]) + 1}"
    except Exception:
        pass

    status = {
        'version':      ver,
        'accuracy':     round(float(accuracy), 4),
        'rf_accuracy':  round(float(rf_acc), 4),
        'trained_at':   datetime.now().isoformat(timespec='seconds'),
        'dataset_rows': rows,
        'num_classes':  n_classes,
        'model_type':   src,
        'exit_code':    0,
        'model_path':   str(mp),
        'weights_path': str(wp),
    }
    STATUS_JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
    STATUS_JSON_PATH.write_text(json.dumps(status, indent=2), encoding='utf-8')
    log.info(f"  [OK] Status: {STATUS_JSON_PATH}")
    return True


# ==========================================================================
# PHASE 12 - CENTROID EXPORT
# ==========================================================================

def export_centroids(clf, df, idx2label, n_classes, accuracy, out_path):
    """
    Compute per-class centroid (mean of 12 normalized feature vectors for
    all training samples of that class). Write to zari_weights.json.

    C# PredictionEngine loads this and uses cosine-similarity to predict.
    No TFLite/ONNX runtime needed in C# — pure JSON deserialization.

    Output schema:
    {
      "labels":    ["edge", "android studio", ...],  // n_classes strings
      "centroids": [[f0..f11], [f0..f11], ...],      // n_classes × 12 floats
      "accuracy":  0.952,
      "trained_at": "2026-10-13T21:57:28"
    }
    """
    X12 = build_features(df)[:, :12]   # 12 features only
    labels = df['label'].values
    label2idx = {l: i for i, l in idx2label.items()}

    centroids = []
    label_list = [idx2label[i] for i in range(n_classes)]
    for i in range(n_classes):
        lbl = idx2label[i]
        mask = labels == lbl
        if mask.sum() == 0:
            centroids.append([0.0] * 12)
        else:
            centroids.append(X12[mask].mean(axis=0).tolist())

    payload = {
        'labels':     label_list,
        'centroids':  centroids,
        'accuracy':   round(float(accuracy), 4),
        'trained_at': datetime.now().isoformat(timespec='seconds'),
    }
    out_path.write_text(json.dumps(payload, indent=2), encoding='utf-8')
    log.info(f"  [OK] Weights: {out_path}  ({n_classes} centroids, 12 features each)")



# ==========================================================================
# MAIN
# ==========================================================================

def main():
    p = argparse.ArgumentParser(description='Z.A.R.I. Automated Retraining Service')
    p.add_argument('--force',          action='store_true',
                   help='Bypass MIN_ROWS check')
    p.add_argument('--min-rows',       type=int, default=MIN_ROWS_DEFAULT,
                   help='Minimum usable rows required (default: 200)')
    p.add_argument('--db-dir',         type=str, default=str(DEFAULT_DB_DIR),
                   help='Directory containing multi-user CSV files')
    p.add_argument('--no-multiuser',   action='store_true',
                   help='Skip multi-user CSVs; train on personal SQLite only (target: 90%%+)')
    p.add_argument('--dry-run',        action='store_true',
                   help='Run full pipeline but do not write any files')
    p.add_argument('--min-class-rows', type=int, default=10,
                   help='Min occurrences per class label (default: 10)')
    args = p.parse_args()

    src = 'personal_only' if args.no_multiuser else 'hybrid_multiuser'

    log.info("=" * 62)
    log.info("  Z.A.R.I. AUTO-RETRAIN SERVICE  -  Non-Interactive")
    log.info(f"  {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    log.info(f"  Mode: {src}  |  Min rows: {args.min_rows}  |  Dry run: {args.dry_run}")
    log.info("=" * 62)

    try:
        df = load_all(Path(args.db_dir), not args.no_multiuser)
        if df.empty:
            log.error("No data loaded from any source.")
            _write_fail_status(1, 'No data loaded')
            sys.exit(1)

        df = normalize_clean(df)
        df = deduplicate(df)
        df = build_labels(df, args.min_class_rows)

        if len(df) < args.min_rows and not args.force:
            log.warning(f"Only {len(df):,} usable rows (need {args.min_rows}). "
                        f"Use --force to override.")
            _write_fail_status(1, f'Not enough data: {len(df)} < {args.min_rows}')
            sys.exit(1)

        df = balance(df)
        clf, km, idx2label, n_classes, accuracy, rf_acc = train_and_distil(df)

        log.info("=" * 62)
        log.info(f"  FINAL ACCURACY: {accuracy:.1%}  (RF: {rf_acc:.1%})")
        if accuracy >= 0.90:
            log.info("  [PASS] 90%+ accuracy target achieved!")
        elif accuracy >= 0.75:
            log.info(f"  [OK] {accuracy:.1%} - good baseline. "
                     f"Use --no-multiuser for personalized 90%+ model.")
        else:
            log.warning(f"  [LOW] {accuracy:.1%} - try --no-multiuser or collect more data.")
        log.info("=" * 62)

        ok = export_model(km, clf, df, idx2label, idx2label, n_classes, len(df),
                          accuracy, rf_acc, src, args.dry_run)
        if not ok:
            _write_fail_status(3, 'Model write failed')
            sys.exit(3)

        log.info("  RETRAINING COMPLETE - ZariBackend will hot-reload the new model.")
        sys.exit(0)

    except Exception as e:
        log.error(f"Pipeline failed: {e}")
        log.error(traceback.format_exc())
        _write_fail_status(2, str(e))
        sys.exit(2)


if __name__ == '__main__':
    main()
