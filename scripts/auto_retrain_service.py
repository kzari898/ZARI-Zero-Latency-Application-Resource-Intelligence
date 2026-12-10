"""
auto_retrain_service.py  -  Z.A.R.I. Automated Retraining Pipeline
===================================================================
Non-interactive, headless. Called by BackgroundDataCollector.cs or Windows Scheduler.

DATA SOURCES merged before training:
  1. SQLite  -> ContextSnapshots table (JSON array ForegroundApps)   [personal, ~4K rows]
               Path: <Documents>/ZARI_Data/zari.db  (real Documents folder, OneDrive or not)
  2. CSVs    -> Multi-user databases folder (pipe-separated)
               Path: --db-dir arg  (default: <Desktop>/databases/)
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


def _shell_folder(csidl: int, name: str) -> Path:
    """The real Documents/Desktop folder, like the engine's Environment.SpecialFolder
    (follows OneDrive or any other redirection; PCs without OneDrive work too)."""
    try:
        import ctypes
        buf = ctypes.create_unicode_buffer(260)
        if ctypes.windll.shell32.SHGetFolderPathW(None, csidl, None, 0, buf) == 0 and buf.value:
            return Path(buf.value)
    except Exception:
        pass
    return USERPROFILE / name


DOCUMENTS = _shell_folder(0x05, 'Documents')   # CSIDL_PERSONAL
DESKTOP   = _shell_folder(0x10, 'Desktop')     # CSIDL_DESKTOPDIRECTORY
ZARI_DATA = DOCUMENTS / 'ZARI_Data'

PERSONAL_DB      = ZARI_DATA / 'zari.db'
PERSONAL_CSV     = ZARI_DATA / 'context_snapshots.csv'
STATUS_JSON_PATH = ZARI_DATA / 'training_status.json'
DEFAULT_DB_DIR   = DESKTOP / 'databases'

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
    # helper processes that are never launched by the user directly
    'steam client webhelper','steamwebhelper','crashpad_handler','nvcontainer',
    'shellhost','file picker ui host','credential ui broker','git-credential-manager',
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


SWITCH_GAP = pd.Timedelta(minutes=10)   # longer silence = PC off / engine stopped: new session
NON_APP_LABELS = {'unknown', 'edge webview', 'file explorer', ''}


def _switches(logs: pd.DataFrame, keep) -> pd.DataFrame:
    """One row per switch to a different app among apps where keep(app) is true.
    prev_app   = the app the user left ('none' at a session start), prev_app_2 = the one before it,
    dwell_sec  = seconds spent in prev_app,
    open_apps  = kept apps open in the log row just before the switch ('|'-joined; ZARI never preloads those).
    ZariBackend/SwitchHistory.cs rebuilds the same values live; keep the two in step."""
    rows, last, before, last_t, since, open_prev = [], None, None, None, None, frozenset()
    opens = logs['open'] if 'open' in logs.columns else [frozenset()] * len(logs)
    for t, a, op in zip(logs['ts'], logs['app'], opens):
        if last_t is not None and t - last_t > SWITCH_GAP:
            last = before = None
        last_t = t
        open_before, open_prev = open_prev, op
        if not keep(a) or a == last:
            continue
        rows.append((t, a, last or 'none', before or 'none', (t - since).total_seconds() if last else 0.0,
                     '|'.join(sorted(x for x in open_before if keep(x)))))
        before, last, since = last, a, t
    return pd.DataFrame(rows, columns=['captured_at', 'label', 'prev_app', 'prev_app_2', 'dwell_sec', 'open_apps'])


def load_switch_events(db_path: Path, min_occ: int) -> pd.DataFrame:
    """
    Training rows from the REAL foreground app (ContextLogs.ActiveApp, written on
    every app change and at least every 30 s), one per switch to another app.
    The live hit rate scores exactly this: did the predicted app come to the
    foreground. (ContextSnapshots.ForegroundApps lists every open window in
    process order, so its first entry is not the app in use.)
    Context columns come from the latest snapshot at most 10 min before the switch.
    prev_app only counts apps that end up as labels, so the engine can rebuild it
    live from the forest's label list (ZariBackend/Program.cs).
    """
    import sqlite3
    if not db_path.exists():
        return pd.DataFrame()
    try:
        conn = sqlite3.connect(str(db_path))
        logs = pd.read_sql("SELECT Timestamp AS ts, ActiveApp AS app, RunningApps AS running FROM ContextLogs", conn)
        snaps = pd.read_sql("""
            SELECT CapturedAt AS ts, WifiConnected AS wifi_connected, WifiSignalDbm AS wifi_signal_dbm,
                   BluetoothEnabled AS bluetooth_enabled, BluetoothDeviceCount AS bluetooth_device_count,
                   BatteryPercent AS battery_percent, IsCharging AS is_charging,
                   CpuTemperature AS cpu_temperature_c, RamUsagePercent AS ram_usage_percent,
                   ForegroundAppCount AS foreground_app_count
            FROM ContextSnapshots""", conn)
        conn.close()
    except Exception as e:
        log.warning(f"  Switch events unavailable ({e}) - using snapshot labels.")
        return pd.DataFrame()

    for d in (logs, snaps):
        d['ts'] = pd.to_datetime(d['ts'], errors='coerce', format='mixed')
        d.dropna(subset=['ts'], inplace=True)
        d.sort_values('ts', kind='stable', inplace=True)
    logs['app'] = logs['app'].fillna('').map(extract_primary_app)
    logs['open'] = logs['running'].fillna('').map(
        lambda r: frozenset(extract_primary_app(x) for x in str(r).split(',') if x.strip()))

    first = _switches(logs, lambda a: a not in SYSTEM_APPS and a not in NON_APP_LABELS)
    if first.empty:
        return pd.DataFrame()
    counts = first['label'].value_counts()
    keep = set(counts[counts >= min_occ].index)
    ev = _switches(logs, lambda a: a in keep)
    if ev.empty:
        return pd.DataFrame()

    ev = pd.merge_asof(ev, snaps.rename(columns={'ts': 'captured_at'}), on='captured_at',
                       direction='backward', tolerance=pd.Timedelta(minutes=10))
    ev['hour_of_day'] = ev['captured_at'].dt.hour
    ev['day_of_week'] = ev['captured_at'].dt.dayofweek + 1          # 1=Mon..7=Sun
    ev['is_weekend']  = (ev['day_of_week'] >= 6).astype(int)
    ev['foreground_apps'] = ev['label']                              # build_labels() re-derives the same label
    ev['captured_at'] = ev['captured_at'].astype(str)
    ev['_source'] = 'switch_events'
    log.info(f"  Switch events: {len(ev):,} app switches from {len(logs):,} foreground-app logs")
    return ev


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


def load_all(db_dir: Path, multiuser: bool, personal_csv: bool = True) -> pd.DataFrame:
    log.info("=" * 62)
    log.info("PHASE 1 - LOADING DATA")
    log.info("=" * 62)
    frames = []
    frames.append(load_sqlite(PERSONAL_DB))
    if personal_csv:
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

INSTALLED_APPS_JSON = ZARI_DATA / 'installed_apps.json'


def load_uninstalled_labels(path: Path = None) -> set:
    """
    Apps the engine's device scan (ZariBackend/InstalledApps.cs) confirmed as
    uninstalled. Their old rows are dropped so the model never predicts (and
    the engine never preloads) an app that is no longer on this PC. Apps the
    scan merely could not locate are kept - only confirmed removals count.
    """
    path = Path(path) if path else INSTALLED_APPS_JSON
    try:
        doc = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return set()
    labels = doc.get('labels', {}) if isinstance(doc, dict) else {}
    return {k for k, v in labels.items() if isinstance(v, dict) and v.get('status') == 'uninstalled'}


def build_labels(df: pd.DataFrame, min_occ: int, uninstalled: set = None) -> pd.DataFrame:
    log.info("=" * 62)
    log.info("PHASE 5-6 - LABEL EXTRACTION")
    log.info("=" * 62)
    df = df.copy()
    df['label'] = df['foreground_apps'].apply(extract_primary_app)
    before = len(df)
    df = df[~df['label'].isin(['unknown','edge webview','file explorer',''])]
    log.info(f"  System labels dropped: {before - len(df):,}")

    gone = load_uninstalled_labels() if uninstalled is None else uninstalled
    if gone:
        before = len(df)
        df = df[~df['label'].isin(gone)]
        log.info(f"  Uninstalled apps dropped: {before - len(df):,} rows ({', '.join(sorted(gone))})")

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

def build_features(df: pd.DataFrame, prev_labels=None) -> np.ndarray:
    """
    Build the feature matrix:
      Indices 0-11: Match context_vector.dart exactly (used in TFLite model).
      Indices 12-13: sin/cos hour encoding (RF-only, improve time-pattern accuracy).
    With prev_labels (RF only, switch-event training; ZariBackend/FeatureVector.cs BuildWithHistory):
      14 .. 14+n-1:   one-hot of prev_app   (the app being left) over prev_labels
      14+n .. 14+2n-1: one-hot of prev_app_2 (the app before it)
    dwell_sec and open-app flags were tested and left out: no gain on closed-app launches
    (model_comparison/closed_app_eval.py, 2026-12-10).
    """
    X14 = _context_features(df)
    if prev_labels is None:
        return X14
    none = pd.Series(['none'] * len(df), index=df.index)
    hist = [df[c] if c in df.columns else none for c in ('prev_app', 'prev_app_2')]
    onehot = [np.stack([(h == l).values for l in prev_labels], axis=1).astype(np.float32) for h in hist]
    return np.hstack([X14] + onehot).astype(np.float32)


def _context_features(df: pd.DataFrame) -> np.ndarray:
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

TEST_FRACTION = 0.2
# Chosen on a validation slice taken from the end of the TRAINING period of
# real data (2026-11-11): without class balancing / class weights the RF keeps
# the real app frequencies and scored 67.6% vs 49.4% (balanced) on validation,
# and 85.6% vs 60.1% on the held-out test period. Balancing pushed
# predictions toward rarely used apps.
RF_PARAMS = dict(n_estimators=200, max_depth=15, min_samples_leaf=5,
                 max_features='sqrt', class_weight=None, random_state=42)
BALANCE_TRAINING = False

# Recent days count more: a row this many days older than the newest one counts half.
# model_comparison/compare_models.py (2026-11-30, retrained daily on real data, next app
# among 2 preloads): 60.9 % with every day equal, 65.1 % with a 7-day half-life, 62.6 % with 14.
RECENCY_HALF_LIFE_DAYS = 7.0


def recency_weights(df: pd.DataFrame, half_life_days: float = RECENCY_HALF_LIFE_DAYS) -> np.ndarray:
    """Per-row training weight 0.5 ** (age / half-life), age counted from the newest row of df.
    Rows without a timestamp count as the oldest ones; no timestamps at all -> every row weighs 1."""
    if 'captured_at' not in df.columns or not half_life_days:
        return np.ones(len(df))
    ts = pd.to_datetime(df['captured_at'], errors='coerce', format='mixed', utc=True)
    if ts.notna().sum() == 0:
        return np.ones(len(df))
    age_days = (ts.max() - ts.fillna(ts.min())).dt.total_seconds().to_numpy() / 86400
    return 0.5 ** (age_days / half_life_days)


# Held-out test = the newest TEST_DAYS days. The candidate model then learns everything
# before them, recent habits included; with the newest 20 % (~19 days on 2026-11-30) it was
# judged on habits it never saw and the install check always kept the older model.
# Fewer than MIN_TEST_ROWS rows in that window, or more than half the data: newest test_frac.
TEST_DAYS = 7
MIN_TEST_ROWS = 100


def split_train_test(df: pd.DataFrame, test_frac: float = TEST_FRACTION, test_days: int = TEST_DAYS):
    """
    Hold out the newest `test_days` days (by captured_at) as the test set, or the
    newest `test_frac` of rows when that window is too small or too large.

    Snapshots taken minutes apart are near-identical, so a random split puts
    copies of the same moment in both sets and inflates accuracy. Training on
    the past and testing on the future matches how the model is used.
    Falls back to a stratified random split only when timestamps are missing,
    and says so in the returned method name.
    """
    from sklearn.model_selection import train_test_split

    if len(df) < 50:
        return df.copy(), df.iloc[0:0].copy(), 'none'

    ts = pd.Series(pd.NaT, index=df.index)
    if 'captured_at' in df.columns:
        ts = pd.to_datetime(df['captured_at'], errors='coerce', format='mixed', utc=True)

    if ts.notna().mean() >= 0.8:
        ts = ts.fillna(ts.min())
        order = ts.sort_values(kind='stable').index
        n_test = int((ts > ts.max() - pd.Timedelta(days=test_days)).sum()) if test_days else 0
        if MIN_TEST_ROWS <= n_test <= len(df) // 2:
            log.info(f"  Test set: the newest {test_days} days ({n_test:,} rows)")
        else:
            n_test = len(order) - int(round(len(order) * (1 - test_frac)))
            log.info(f"  Test set: the newest {test_frac:.0%} of rows ({n_test:,} rows)")
        cut = len(order) - n_test
        return df.loc[order[:cut]].copy(), df.loc[order[cut:]].copy(), 'chronological'

    counts = df['label'].value_counts()
    strat = df['label'] if counts.min() >= 2 and len(counts) > 1 else None
    tr, te = train_test_split(df, test_size=test_frac, random_state=42, stratify=strat)
    return tr.copy(), te.copy(), 'random'


MAX_SLOTS = 5   # PreloadSettings.MaxSlots (ZariBackend/PreloadPlanner.cs)


def evaluate_proba(proba: np.ndarray, classes: np.ndarray, y_true: np.ndarray) -> dict:
    """Top-1, top-3, macro-F1 and top_k[k-1] = "true app among the k best" for k = 1..MAX_SLOTS,
    for a probability matrix whose columns are `classes`. top_k is what a user who preloads k apps gets."""
    from sklearn.metrics import f1_score
    if len(y_true) == 0:
        return {'top1': None, 'top3': None, 'top_k': None, 'macro_f1': None, 'n': 0}
    top = classes[np.argsort(-proba, axis=1, kind='stable')[:, :MAX_SLOTS]]
    hit_at = [round(float(np.mean([t in row[:k] for t, row in zip(y_true, top)])), 4)
              for k in range(1, MAX_SLOTS + 1)]
    return {
        'top1':     hit_at[0],
        'top3':     hit_at[2],
        'top_k':    hit_at,
        'macro_f1': round(float(f1_score(y_true, top[:, 0], average='macro', zero_division=0)), 4),
        'n':        int(len(y_true)),
    }


def forest_proba(forest: dict, X) -> np.ndarray:
    """predict_proba of an exported zari-forest-v1 dict, with the C# ForestModel rule
    (a row goes left when float32(x[feature]) <= threshold)."""
    X = np.atleast_2d(np.asarray(X, dtype=np.float32))
    out = np.zeros((len(X), len(forest['labels'])))
    rows = np.arange(len(X))
    for tree in forest['trees']:
        feat, thr = np.asarray(tree['feature']), np.asarray(tree['threshold'])
        left, right = np.asarray(tree['left']), np.asarray(tree['right'])
        node = np.zeros(len(X), dtype=int)
        while True:
            f = feat[node]
            live = f != -1
            if not live.any():
                break
            n, r = node[live], rows[live]
            node[live] = np.where(X[r, f[live]].astype(np.float64) <= thr[n], left[n], right[n])
        for i, leaf in enumerate(node):
            v = tree['values'][leaf]
            out[i, np.asarray(v[0::2], dtype=int)] += v[1::2]
    return out / len(forest['trees'])


def load_incumbent(model_dir: Path):
    """The forest the engine runs now (model_dir/zari_forest.json), or None."""
    try:
        f = json.loads((Path(model_dir) / 'zari_forest.json').read_text(encoding='utf-8'))
        return f if f.get('format') == FOREST_FORMAT and f.get('trees') else None
    except (OSError, ValueError):
        return None


def preload_slots(settings_path=None) -> int:
    """The user's "apps to preload" (Documents/ZARI_Data/zari_settings.json), 1..MAX_SLOTS, default 5."""
    try:
        doc = json.loads(Path(settings_path or ZARI_DATA / 'zari_settings.json').read_text(encoding='utf-8'))
        return int(min(MAX_SLOTS, max(1, int(doc.get('max_preload_apps', 5)))))
    except (OSError, ValueError, TypeError, AttributeError):
        return 5


MIN_COMPARE_ROWS = 50   # fewer test rows newer than the installed model: too noisy to judge


def keep_incumbent(metrics: dict, slots: int):
    """
    Install the new model only if it is at least as good as the installed one on the
    same held-out rows the installed model never saw (newer than its trained_at),
    measured as the user gets it: the true app among their `slots` preloaded apps.
    Returns (keep_installed, reason).
    """
    new = (metrics.get('rf_on_compare') or {}).get('top_k')
    old = (metrics.get('incumbent') or {}).get('top_k')
    if not (metrics.get('rf') or {}).get('top_k'):
        return False, 'no held-out test rows: installing the new model'
    if not new or not old:
        return False, 'no comparable installed model (or too few newer rows): installing the new model'
    n, o = new[slots - 1], old[slots - 1]
    if n + 1e-9 >= o:
        return False, f'new model {n:.1%} >= installed {o:.1%} (next app in {slots} preloads): installed'
    return True, f'new model {n:.1%} < installed {o:.1%} (next app in {slots} preloads): kept the installed model'


def write_kept_status(status_path: Path, metrics: dict, reason: str, rows: int, src: str):
    """The installed model stays: report ITS scores on the new test rows (new model's under
    'candidate'). trained_at = this attempt, so the engine's weekly check does not retrain again at once."""
    old = {}
    try:
        old = json.loads(Path(status_path).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        pass
    inc = metrics['incumbent']   # scored on the rows it never saw
    old.update({
        'accuracy':            inc['top1'],
        'rf_accuracy':         inc['top1'],
        'metrics':             {**metrics, 'rf': inc, 'candidate': metrics['rf_on_compare']},
        'trained_at':          datetime.now().isoformat(timespec='seconds'),
        'dataset_rows':        rows,
        'model_type':          src,
        'exit_code':           0,
        'kept_previous_model': True,
        'install_decision':    reason,
    })
    Path(status_path).parent.mkdir(parents=True, exist_ok=True)
    Path(status_path).write_text(json.dumps(old, indent=2), encoding='utf-8')


def hour_baseline(train_df: pd.DataFrame, test_df: pd.DataFrame) -> dict:
    """Trivial predictor: the app most used at this hour in the training data."""
    if test_df.empty:
        return {'top1': None, 'n': 0}
    overall = train_df['label'].value_counts().idxmax()
    by_hour = (train_df.groupby(train_df['hour_of_day'].astype(int))['label']
               .agg(lambda s: s.value_counts().idxmax()).to_dict())
    pred = test_df['hour_of_day'].astype(int).map(by_hour).fillna(overall)
    return {'top1': round(float(np.mean(pred.values == test_df['label'].values)), 4),
            'n': int(len(test_df))}


def centroid_scores(train_X12, train_y, test_X12, classes):
    """Legacy C# method (cosine similarity to class means), evaluated for comparison."""
    cents = np.stack([train_X12[train_y == c].mean(axis=0) if np.any(train_y == c)
                      else np.zeros(train_X12.shape[1]) for c in classes])
    a = test_X12 / np.maximum(np.linalg.norm(test_X12, axis=1, keepdims=True), 1e-9)
    b = cents / np.maximum(np.linalg.norm(cents, axis=1, keepdims=True), 1e-9)
    return a @ b.T


def distil_network(clf, X14: np.ndarray, n: int, weights: np.ndarray):
    """
    The neural network (the engine's second opinion, and the Flutter TFLite model) learns to
    copy the forest's probabilities on the 12 base features, with the same recency weights.
    """
    log.info("=" * 62)
    log.info(f"PHASE 10 - KERAS DISTILLATION (12 features for TFLite, {len(X14):,} rows)")
    log.info("=" * 62)
    import tensorflow as tf
    tf.keras.utils.set_random_seed(42)   # same data -> same network (runs were varying 73-82%)

    X12 = X14[:, :12]
    # Soft labels from the RF over ALL n classes (RF may not have seen every class).
    y_soft = np.zeros((len(X14), n), np.float32)
    y_soft[:, clf.classes_] = clf.predict_proba(X14)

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
    km.fit(X12, y_soft,
           sample_weight=np.asarray(weights, dtype=np.float32),
           epochs=100,
           batch_size=(32 if len(X12) > 500 else 16),
           verbose=0,
           validation_split=(0.1 if len(X12) > 100 else 0.0),
           callbacks=[
               tf.keras.callbacks.EarlyStopping(patience=12, restore_best_weights=True),
               tf.keras.callbacks.ReduceLROnPlateau(patience=5, factor=0.5, min_lr=1e-5),
           ])
    return km


def refit_on_all(df: pd.DataFrame, idx2label: dict, skip_keras: bool = False):
    """
    After the held-out test and the install check: train the shipped models on ALL rows,
    newest days included (they were the test set until now), with the same recency weights.
    The reported accuracy stays the held-out one (a slight underestimate of this model).
    """
    from sklearn.ensemble import RandomForestClassifier
    label2idx = {l: i for i, l in idx2label.items()}
    prev_labels = [idx2label[i] for i in range(len(idx2label))] if 'prev_app' in df.columns else None
    all_rows = balance(df) if BALANCE_TRAINING else df.reset_index(drop=True)
    X14 = build_features(all_rows, prev_labels)
    y   = all_rows['label'].map(label2idx).values
    w   = recency_weights(all_rows)
    log.info("=" * 62)
    log.info(f"PHASE 10b - FINAL FIT ON ALL {len(all_rows):,} ROWS (newest days included)")
    log.info("=" * 62)
    clf = RandomForestClassifier(n_jobs=-1, **RF_PARAMS)
    clf.fit(X14, y, sample_weight=w)
    km = None if skip_keras else distil_network(clf, X14, len(idx2label), w)
    return clf, km


def train_and_distil(df: pd.DataFrame, skip_keras: bool = False, incumbent: dict = None):
    """
    Split by time FIRST, balance only the training part, then train and score
    every model on the untouched future rows. Balancing before the split (the
    old order) copied upsampled rows into both sets.
    """
    from sklearn.ensemble import RandomForestClassifier
    from sklearn.metrics import classification_report

    label_list = sorted(df['label'].unique())
    label2idx  = {l: i for i, l in enumerate(label_list)}
    idx2label  = {i: l for l, i in label2idx.items()}
    n = len(label_list)

    train_df, test_df, split_method = split_train_test(df)
    log.info("=" * 62)
    log.info(f"PHASE 8b - SPLIT: {split_method}  train={len(train_df):,}  test={len(test_df):,}")
    log.info("=" * 62)
    if split_method == 'random':
        log.warning("  captured_at missing for >20% of rows - using a random split; "
                    "accuracy will be optimistic.")

    train_bal = balance(train_df) if BALANCE_TRAINING else train_df.reset_index(drop=True)

    # Switch-event rows carry the app being left: the forest also gets it as input.
    prev_labels = label_list if 'prev_app' in df.columns else None
    X14tr = build_features(train_bal, prev_labels)
    y_tr  = train_bal['label'].map(label2idx).values
    X14te = build_features(test_df, prev_labels) if len(test_df) else np.zeros((0, X14tr.shape[1]), np.float32)
    y_te  = test_df['label'].map(label2idx).values if len(test_df) else np.zeros(0, int)
    X12tr, X12te = X14tr[:, :12], X14te[:, :12]

    w_tr  = recency_weights(train_bal)

    log.info("=" * 62)
    log.info(f"PHASE 9 - RANDOM FOREST  ({n} classes, {len(train_bal):,} training rows, "
             f"recent days weighted, half-life {RECENCY_HALF_LIFE_DAYS:g} d)")
    log.info("=" * 62)
    clf = RandomForestClassifier(n_jobs=-1, **RF_PARAMS)
    clf.fit(X14tr, y_tr, sample_weight=w_tr)

    metrics = {'split': split_method,
               'target': 'next_app_switch' if prev_labels else 'snapshot_first_app',
               'train_rows': int(len(train_df)), 'test_rows': int(len(test_df)),
               'unseen_test_labels': int(np.sum(~np.isin(y_te, clf.classes_)))}
    if prev_labels:
        metrics['prev_app_labels'] = prev_labels
    if len(test_df):
        metrics['rf'] = evaluate_proba(clf.predict_proba(X14te), clf.classes_, y_te)
        metrics['baseline_hour'] = hour_baseline(train_df, test_df)
        if prev_labels:
            # Trivial predictor: the app most often opened after the one being left.
            after = train_df.groupby('prev_app')['label'].agg(lambda s: s.value_counts().idxmax())
            pred = test_df['prev_app'].map(after).fillna(train_df['label'].value_counts().idxmax())
            metrics['baseline_prev_app'] = {'top1': round(float(np.mean(pred.values == test_df['label'].values)), 4),
                                            'n': int(len(test_df))}
            log.info(f"  After-app baseline top-1 {metrics['baseline_prev_app']['top1']:.1%}")
        metrics['centroid_legacy'] = evaluate_proba(
            centroid_scores(X12tr, y_tr, X12te, clf.classes_), clf.classes_, y_te)
        log.info(f"  RF (deployed)     top-1 {metrics['rf']['top1']:.1%}  "
                 f"top-3 {metrics['rf']['top3']:.1%}  macro-F1 {metrics['rf']['macro_f1']:.3f}")
        if incumbent is not None and incumbent.get('n_features') == X14te.shape[1]:
            # Both models on the same test rows, but only rows newer than the installed model:
            # older ones may be in its training data and would favour it.
            seen_until = pd.to_datetime(incumbent.get('trained_at'), errors='coerce')
            when = pd.to_datetime(test_df['captured_at'], errors='coerce', format='mixed')
            fresh = (when > seen_until).values if pd.notna(seen_until) else np.ones(len(test_df), bool)
            metrics['compare_rows'] = int(fresh.sum())
            if fresh.sum() >= MIN_COMPARE_ROWS:
                y_str = np.array([idx2label[i] for i in y_te[fresh]])
                metrics['incumbent'] = evaluate_proba(forest_proba(incumbent, X14te[fresh]),
                                                      np.array(incumbent['labels']), y_str)
                metrics['incumbent']['trained_at'] = incumbent.get('trained_at')
                metrics['rf_on_compare'] = evaluate_proba(clf.predict_proba(X14te[fresh]),
                                                          np.array([idx2label[c] for c in clf.classes_]), y_str)
                log.info(f"  On {fresh.sum():,} rows newer than the installed model: new top-1 "
                         f"{metrics['rf_on_compare']['top1']:.1%} vs installed {metrics['incumbent']['top1']:.1%}")
            else:
                log.info(f"  Only {fresh.sum()} test rows are newer than the installed model - no fair comparison.")
        log.info(f"  Hour baseline     top-1 {metrics['baseline_hour']['top1']:.1%}")
        log.info(f"  Centroid (legacy) top-1 {metrics['centroid_legacy']['top1']:.1%}")
        present = sorted(set(y_te) & set(clf.classes_))
        log.info("\n" + classification_report(
            y_te, clf.predict(X14te), labels=present,
            target_names=[idx2label[i] for i in present], zero_division=0))
    else:
        log.warning("  Too few rows for a held-out test set - no accuracy reported.")

    rf_acc = metrics.get('rf', {}).get('top1') or 0.0

    if skip_keras:
        return clf, None, idx2label, n, rf_acc, rf_acc, metrics, X14te

    km = distil_network(clf, X14tr, n, w_tr)

    if len(X12te):
        metrics['keras_tflite'] = evaluate_proba(
            km.predict(X12te, verbose=0), np.arange(n), y_te)
        log.info(f"  Keras/TFLite (Flutter) top-1 {metrics['keras_tflite']['top1']:.1%}")

    # Reported accuracy = the model the C# engine actually runs (the RF),
    # not the best of several models.
    return clf, km, idx2label, n, rf_acc, rf_acc, metrics, X14te


# ==========================================================================
# PHASE 11 - EXPORT
# ==========================================================================

FOREST_FORMAT = 'zari-forest-v1'
PARITY_ROWS   = 64


def forest_to_dict(clf, idx2label, metrics, parity_X=None, prev_labels=None) -> dict:
    """
    Serialise a fitted RandomForestClassifier for the pure-C# ForestModel.

    Per tree, node arrays mirror sklearn's tree_: feature (-1 = leaf),
    threshold, left, right; `values[i]` is a flat [class, prob, class, prob...]
    list for leaves (empty for split nodes). sklearn sends a row left when
    float32(x[feature]) <= threshold; C# does the same.
    `parity` holds sample inputs with sklearn's predict_proba so the C# loader
    can refuse a file it does not reproduce exactly.
    """
    trees = []
    for est in clf.estimators_:
        t = est.tree_
        vals = t.value[:, 0, :]
        sums = vals.sum(axis=1, keepdims=True)
        probs = vals / np.where(sums == 0, 1, sums)
        leaf_vals = []
        for i in range(t.node_count):
            if t.children_left[i] == -1:
                nz = np.nonzero(probs[i] > 0)[0]
                leaf_vals.append([v for c in nz for v in (int(c), round(float(probs[i][c]), 7))])
            else:
                leaf_vals.append([])
        is_leaf = t.children_left == -1
        trees.append({
            'feature':   np.where(is_leaf, -1, t.feature).astype(int).tolist(),
            'threshold': np.where(is_leaf, 0.0, t.threshold).astype(float).tolist(),
            'left':      t.children_left.astype(int).tolist(),
            'right':     t.children_right.astype(int).tolist(),
            'values':    leaf_vals,
        })

    parity = []
    if parity_X is not None and len(parity_X):
        px = np.asarray(parity_X[:PARITY_ROWS], dtype=np.float32)
        for x, p in zip(px, clf.predict_proba(px)):
            parity.append({'x': [float(v) for v in x], 'proba': [round(float(v), 7) for v in p]})

    out = {
        'format':     FOREST_FORMAT,
        'n_features': int(clf.n_features_in_),
        'labels':     [idx2label[int(c)] for c in clf.classes_],
        'trees':      trees,
        'metrics':    metrics,
        'trained_at': datetime.now().isoformat(timespec='seconds'),
        'parity':     parity,
    }
    if prev_labels:
        out['prev_app_labels'] = list(prev_labels)   # order of both one-hot blocks from feature 14 (FeatureVector.cs)
    return out


MLP_FORMAT = 'zari-mlp-v1'


def mlp_to_dict(km, idx2label, n_classes, metrics, parity_X12=None) -> dict:
    """
    Serialise the Keras network (Dense layers only; Dropout is inactive at
    inference) for the pure-C# MlpModel, which uses it as the second opinion
    that checks the forest. `parity` rows hold Keras outputs so the C# loader
    rejects a file it does not reproduce.
    """
    layers = []
    for layer in km.layers:
        if not layer.__class__.__name__ == 'Dense':
            continue
        w, b = layer.get_weights()
        layers.append({
            'activation': layer.get_config()['activation'],
            'weights':    [[round(float(v), 8) for v in row] for row in w.T],   # [out][in]
            'bias':       [round(float(v), 8) for v in b],
        })
    parity = []
    if parity_X12 is not None and len(parity_X12):
        px = np.asarray(parity_X12[:PARITY_ROWS], dtype=np.float32)
        for x, p in zip(px, km.predict(px, verbose=0)):
            parity.append({'x': [float(v) for v in x], 'proba': [round(float(v), 7) for v in p]})
    return {
        'format':     MLP_FORMAT,
        'n_features': int(km.input_shape[-1]),
        'labels':     [idx2label[i] for i in range(n_classes)],
        'layers':     layers,
        'metrics':    (metrics or {}).get('keras_tflite', {}),
        'trained_at': datetime.now().isoformat(timespec='seconds'),
        'parity':     parity,
    }


def export_model(km, clf_ref, df_ref, idx2label_ref, idx2label, n_classes, rows, accuracy,
                 rf_acc, src, dry_run, metrics=None, test_X14=None,
                 model_dir=None, status_path=None, sync=True) -> bool:
    model_dir   = Path(model_dir) if model_dir else MODEL_DIR
    status_path = Path(status_path) if status_path else STATUS_JSON_PATH
    log.info("=" * 62)
    log.info("PHASE 11 - EXPORT")
    log.info("=" * 62)

    tflite_bytes = None
    if km is not None:
        import tensorflow as tf
        conv = tf.lite.TFLiteConverter.from_keras_model(km)
        conv.optimizations = [tf.lite.Optimize.DEFAULT]
        tflite_bytes = conv.convert()

    prev_labels = (metrics or {}).get('prev_app_labels')
    parity_src = test_X14 if test_X14 is not None and len(test_X14) else build_features(df_ref, prev_labels)
    forest = forest_to_dict(clf_ref, idx2label, metrics or {}, parity_src, prev_labels)
    mlp = mlp_to_dict(km, idx2label, n_classes, metrics, parity_src[:, :12]) if km is not None else None

    if dry_run:
        size_kb = len(json.dumps(forest, separators=(',', ':'))) / 1024
        log.info(f"  [DRY RUN] Nothing written. Forest JSON would be {size_kb:,.0f} KB.")
        return True

    model_dir.mkdir(parents=True, exist_ok=True)
    mp = model_dir / 'zari_rf.tflite'
    lp = model_dir / 'zari_labels.txt'
    wp = model_dir / 'zari_weights.json'
    fp = model_dir / 'zari_forest.json'
    np_ = model_dir / 'zari_mlp.json'
    try:
        if tflite_bytes is not None:
            mp.write_bytes(tflite_bytes)
            log.info(f"  [OK] TFLite : {mp}  ({mp.stat().st_size / 1024:.1f} KB)")
        lp.write_text('\n'.join(idx2label[i] for i in range(n_classes)), encoding='utf-8')
        # Write to a temp file and rename, so the C# engine never reads half a file.
        tmp = fp.with_suffix('.json.tmp')
        tmp.write_text(json.dumps(forest, separators=(',', ':')), encoding='utf-8')
        os.replace(tmp, fp)
        log.info(f"  [OK] Forest : {fp}  ({fp.stat().st_size / 1024:.0f} KB, "
                 f"{len(forest['trees'])} trees)  <- used by C# PredictionEngine")
        if mlp is not None:
            tmp = np_.with_suffix('.json.tmp')
            tmp.write_text(json.dumps(mlp, separators=(',', ':')), encoding='utf-8')
            os.replace(tmp, np_)
            log.info(f"  [OK] MLP    : {np_}  ({len(mlp['layers'])} dense layers)  <- C# verifier / backup")
        log.info(f"  [OK] Labels : {lp}  ({n_classes} classes)")
    except Exception as e:
        log.error(f"  [FAIL] Write error: {e}")
        return False

    # Legacy centroid file, kept as the C# fallback when no forest is present.
    try:
        export_centroids(clf_ref, df_ref, idx2label_ref, n_classes, accuracy, wp)
    except Exception as e:
        log.warning(f"  [WARN] Centroid export failed (non-fatal): {e}")

    if sync:
        sync_targets = [
            PROJECT_ROOT / 'assets' / 'models',
            ZARI_DATA / 'models',
            Path('C:/ZARI/models'),
        ]
        import shutil
        for target in sync_targets:
            try:
                target.mkdir(parents=True, exist_ok=True)
                for f in [mp, lp, wp, fp, np_]:
                    if f.exists():
                        shutil.copy2(f, target / f.name)
                log.info(f"  [SYNC] Synchronized models to: {target}")
            except Exception as se:
                log.debug(f"  [SYNC-SKIP] Could not sync to {target}: {se}")

    ver = '1.1'
    try:
        if status_path.exists():
            p = json.loads(status_path.read_text(encoding='utf-8')) \
                    .get('version', '1.0').split('.')
            ver = f"{p[0]}.{int(p[1]) + 1}"
    except Exception:
        pass

    status = {
        'version':      ver,
        'accuracy':     round(float(accuracy), 4),   # RF top-1 on held-out future rows
        'rf_accuracy':  round(float(rf_acc), 4),
        'metrics':      metrics or {},
        'trained_at':   datetime.now().isoformat(timespec='seconds'),
        'dataset_rows': rows,
        'num_classes':  n_classes,
        'model_type':   src,
        'exit_code':    0,
        'model_path':   str(mp),
        'forest_path':  str(fp),
        'weights_path': str(wp),
    }
    status_path.parent.mkdir(parents=True, exist_ok=True)
    status_path.write_text(json.dumps(status, indent=2), encoding='utf-8')
    log.info(f"  [OK] Status: {status_path}")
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
    p.add_argument('--sqlite',         type=str, default=None,
                   help='Read snapshots from this zari.db instead of the default')
    p.add_argument('--model-dir',      type=str, default=None,
                   help='Write models here instead of the ZariBackend bin folder')
    p.add_argument('--status-path',    type=str, default=None,
                   help='Write training_status.json here')
    p.add_argument('--no-sync',        action='store_true',
                   help='Do not copy models to assets/, ZARI_Data/ or C:/ZARI/')
    p.add_argument('--skip-keras',     action='store_true',
                   help='Skip the Keras/TFLite model (Flutter); forest only')
    p.add_argument('--installed-apps', type=str, default=None,
                   help='installed_apps.json from the engine (default: Documents/ZARI_Data)')
    p.add_argument('--always-install', action='store_true',
                   help='Install the new model even if it scores lower than the installed one')
    p.add_argument('--settings',       type=str, default=None,
                   help='zari_settings.json with max_preload_apps (default: Documents/ZARI_Data)')
    p.add_argument('--switch-events',  action='store_true',
                   help='train on real app switches with the last 2 apps as input (the engine passes this; '
                        'falls back to snapshot labels while fewer than --min-rows switches are logged)')
    args = p.parse_args()

    global PERSONAL_DB, STATUS_JSON_PATH
    if args.sqlite:
        PERSONAL_DB = Path(args.sqlite)
    if args.status_path:
        STATUS_JSON_PATH = Path(args.status_path)

    src = 'personal_only' if args.no_multiuser else 'hybrid_multiuser'

    log.info("=" * 62)
    log.info("  Z.A.R.I. AUTO-RETRAIN SERVICE  -  Non-Interactive")
    log.info(f"  {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    log.info(f"  Mode: {src}  |  Min rows: {args.min_rows}  |  Dry run: {args.dry_run}")
    log.info("=" * 62)

    try:
        uninstalled = load_uninstalled_labels(args.installed_apps)
        # Preferred: real app switches. Old snapshot labels only while too few are logged.
        events = load_switch_events(PERSONAL_DB, args.min_class_rows) if args.switch_events else pd.DataFrame()
        if len(events) >= args.min_rows:
            src += '_switches'
            df = build_labels(normalize_clean(events), args.min_class_rows, uninstalled=uninstalled)
        else:
            log.info(f"  Only {len(events):,} app switches logged - training on snapshot labels.")
            # An explicit --sqlite means "train on exactly this database".
            df = load_all(Path(args.db_dir), not args.no_multiuser,
                          personal_csv=args.sqlite is None)
            if df.empty:
                log.error("No data loaded from any source.")
                _write_fail_status(1, 'No data loaded')
                sys.exit(1)

            df = normalize_clean(df)
            df = deduplicate(df)
            df = build_labels(df, args.min_class_rows, uninstalled=uninstalled)

        if len(df) < args.min_rows and not args.force:
            log.warning(f"Only {len(df):,} usable rows (need {args.min_rows}). "
                        f"Use --force to override.")
            _write_fail_status(1, f'Not enough data: {len(df)} < {args.min_rows}')
            sys.exit(1)

        # Balancing now happens inside train_and_distil, on the training split only.
        incumbent = load_incumbent(args.model_dir or MODEL_DIR)
        clf, km, idx2label, n_classes, accuracy, rf_acc, metrics, test_X14 = \
            train_and_distil(df, skip_keras=args.skip_keras, incumbent=incumbent)

        log.info("=" * 62)
        log.info(f"  HELD-OUT ACCURACY ({metrics['split']} split, deployed RF): {accuracy:.1%}")
        if 'rf' in metrics:
            log.info(f"  top-3: {metrics['rf']['top3']:.1%}  |  "
                     f"hour baseline: {metrics['baseline_hour']['top1']:.1%}")
            if accuracy <= metrics['baseline_hour']['top1']:
                log.warning("  [LOW] The model does not beat the 'most common app this hour' baseline.")
        slots = preload_slots(args.settings)
        keep, reason = (False, 'check skipped (--always-install)') if args.always_install \
            else keep_incumbent(metrics, slots)
        metrics['install_decision'] = reason
        log.info(f"  Install check: {reason}")
        log.info("=" * 62)
        if keep:
            if not args.dry_run:
                write_kept_status(Path(args.status_path) if args.status_path else STATUS_JSON_PATH,
                                  metrics, reason, len(df), src)
            log.info("  RETRAINING COMPLETE - installed model kept (the new one scored lower).")
            sys.exit(0)

        # Scored on the held-out newest rows; now learn those rows too before shipping.
        clf, km = refit_on_all(df, idx2label, skip_keras=args.skip_keras)
        metrics['final_fit'] = (f'all {len(df)} rows, recent days weighted '
                                f'(half-life {RECENCY_HALF_LIFE_DAYS:g} d); accuracy above is from the held-out test')
        ok = export_model(km, clf, df, idx2label, idx2label, n_classes, len(df),
                          accuracy, rf_acc, src, args.dry_run, metrics=metrics,
                          test_X14=test_X14, model_dir=args.model_dir,
                          status_path=args.status_path, sync=not args.no_sync)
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
