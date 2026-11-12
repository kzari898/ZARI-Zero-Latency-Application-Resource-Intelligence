"""
End-to-end tests for scripts/auto_retrain_service.py on synthetic data.

Run:  python -m unittest discover -s scripts/tests -v
Never touches real user data: every path points into a temp directory.
"""
import json
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, timedelta
from pathlib import Path

import numpy as np

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import auto_retrain_service as ars  # noqa: E402


def make_synthetic_db(path: Path, days: int = 21, seed: int = 7) -> int:
    """Snapshots every 10 minutes with clear time-of-day app habits plus noise."""
    rng = np.random.default_rng(seed)
    conn = sqlite3.connect(path)
    conn.execute("""CREATE TABLE ContextSnapshots (
        HourOfDay INT, DayOfWeek INT, IsWeekend INT, WifiConnected INT,
        WifiSignalDbm REAL, BluetoothEnabled INT, BluetoothDeviceCount INT,
        BatteryPercent REAL, IsCharging INT, CpuTemperature REAL,
        RamUsagePercent REAL, ForegroundApps TEXT, ForegroundAppCount INT,
        CapturedAt TEXT)""")
    start = datetime(2026, 10, 1, 0, 0)
    rows = 0
    t = start
    while t < start + timedelta(days=days):
        h, dow = t.hour, t.isoweekday()
        weekend = dow >= 6
        if 7 <= h < 9:
            app = 'outlook'
        elif 9 <= h < 17 and not weekend:
            app = 'code' if rng.random() < 0.8 else 'teams'
        elif 17 <= h < 23:
            app = 'steam' if weekend else ('chrome' if rng.random() < 0.7 else 'spotify')
        else:
            t += timedelta(minutes=10)
            continue
        if rng.random() < 0.1:   # noise
            app = rng.choice(['chrome', 'code', 'spotify', 'teams', 'outlook', 'steam'])
        apps = [f'{app}.exe', 'explorer.exe']
        conn.execute("INSERT INTO ContextSnapshots VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)", (
            h, dow, int(weekend), 1, float(-50 - rng.integers(0, 30)), 1,
            int(rng.integers(0, 3)), float(rng.integers(20, 100)), int(rng.random() < 0.5),
            float(40 + rng.integers(0, 20)), float(40 + rng.integers(0, 40)),
            json.dumps(apps), len(apps), t.strftime('%Y-%m-%d %H:%M:%S')))
        rows += 1
        t += timedelta(minutes=10)
    conn.commit()
    conn.close()
    return rows


def forest_predict(forest: dict, x) -> np.ndarray:
    """Reference implementation of the C# ForestModel traversal."""
    x = np.asarray(x, dtype=np.float32)
    out = np.zeros(len(forest['labels']))
    for tree in forest['trees']:
        i = 0
        while tree['feature'][i] != -1:
            f = tree['feature'][i]
            i = tree['left'][i] if float(x[f]) <= tree['threshold'][i] else tree['right'][i]
        v = tree['values'][i]
        for c, p in zip(v[0::2], v[1::2]):
            out[int(c)] += p
    return out / len(forest['trees'])


class RetrainPipelineTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        root = Path(cls.tmp.name)
        cls.db = root / 'zari.db'
        cls.rows = make_synthetic_db(cls.db)
        cls.model_dir = root / 'models'
        cls.status = root / 'training_status.json'
        cls.proc = subprocess.run(
            [sys.executable, str(SCRIPTS / 'auto_retrain_service.py'),
             '--sqlite', str(cls.db), '--model-dir', str(cls.model_dir),
             '--status-path', str(cls.status), '--no-sync', '--skip-keras',
             '--no-multiuser', '--min-rows', '100',
             '--installed-apps', str(root / 'no_installed_apps.json')],
            capture_output=True, text=True, timeout=600)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_pipeline_succeeds(self):
        self.assertEqual(self.proc.returncode, 0, self.proc.stdout[-3000:] + self.proc.stderr[-3000:])

    def test_status_reports_honest_metrics(self):
        status = json.loads(self.status.read_text(encoding='utf-8'))
        m = status['metrics']
        self.assertEqual(m['split'], 'chronological')
        self.assertGreater(m['test_rows'], 0)
        for key in ('top1', 'top3', 'macro_f1'):
            self.assertIn(key, m['rf'])
        self.assertGreaterEqual(m['rf']['top3'], m['rf']['top1'])
        # Reported accuracy is the deployed RF, not a max over models.
        self.assertEqual(status['accuracy'], m['rf']['top1'])
        # Clear synthetic habits: the model should beat the hour-only baseline or tie it.
        self.assertGreaterEqual(m['rf']['top1'] + 1e-9, m['baseline_hour']['top1'] - 0.05)

    def test_forest_export_matches_sklearn(self):
        forest = json.loads((self.model_dir / 'zari_forest.json').read_text(encoding='utf-8'))
        self.assertEqual(forest['format'], ars.FOREST_FORMAT)
        self.assertEqual(forest['n_features'], 14)
        self.assertGreater(len(forest['parity']), 0)
        for row in forest['parity']:
            np.testing.assert_allclose(forest_predict(forest, row['x']), row['proba'], atol=1e-5)


class SplitTest(unittest.TestCase):
    def test_chronological_split_holds_out_latest_rows(self):
        import pandas as pd
        n = 200
        df = pd.DataFrame({
            'captured_at': pd.date_range('2026-01-01', periods=n, freq='h').astype(str)[::-1],
            'label': ['a', 'b'] * (n // 2),
        })
        train, test, method = ars.split_train_test(df)
        self.assertEqual(method, 'chronological')
        self.assertEqual(len(test), 40)
        self.assertLess(pd.to_datetime(train['captured_at']).max(),
                        pd.to_datetime(test['captured_at']).min())

    def test_random_split_when_no_timestamps(self):
        import pandas as pd
        df = pd.DataFrame({'label': ['a', 'b'] * 50})
        _, _, method = ars.split_train_test(df)
        self.assertEqual(method, 'random')


if __name__ == '__main__':
    unittest.main()
