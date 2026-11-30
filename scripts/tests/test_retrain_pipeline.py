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

DATA_START = datetime(2026, 10, 1, 0, 0)
DAYS = 21
OLD_DAYS = DAYS - ars.TEST_DAYS - 1   # installed model's data ends before the newest TEST_DAYS (the test set)


def make_synthetic_db(path: Path, days: int = DAYS, seed: int = 7) -> int:
    """Snapshots every 10 minutes with clear time-of-day app habits plus noise."""
    rng = np.random.default_rng(seed)
    conn = sqlite3.connect(path)
    conn.execute("""CREATE TABLE ContextSnapshots (
        HourOfDay INT, DayOfWeek INT, IsWeekend INT, WifiConnected INT,
        WifiSignalDbm REAL, BluetoothEnabled INT, BluetoothDeviceCount INT,
        BatteryPercent REAL, IsCharging INT, CpuTemperature REAL,
        RamUsagePercent REAL, ForegroundApps TEXT, ForegroundAppCount INT,
        CapturedAt TEXT)""")
    start = DATA_START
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
    """One row through the exported forest (same rule as the C# ForestModel)."""
    return ars.forest_proba(forest, [x])[0]


class RetrainPipelineTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        root = Path(cls.tmp.name)
        cls.db = root / 'zari.db'
        cls.rows = make_synthetic_db(cls.db)
        # First run sees only the first OLD_DAYS days; same seed, so they match the full DB's start.
        old_db = root / 'zari_old.db'
        make_synthetic_db(old_db, days=OLD_DAYS)
        cls.model_dir = root / 'models'
        cls.status = root / 'training_status.json'
        cls.proc = subprocess.run(
            [sys.executable, str(SCRIPTS / 'auto_retrain_service.py'),
             '--sqlite', str(old_db), '--model-dir', str(cls.model_dir),
             '--status-path', str(cls.status), '--no-sync', '--skip-keras',
             '--no-multiuser', '--min-rows', '100',
             '--installed-apps', str(root / 'no_installed_apps.json')],
            capture_output=True, text=True, timeout=600)
        # Second run on all DAYS days, with the first run's model installed. Its trained_at is set
        # to the end of its data, so the held-out newest TEST_DAYS days are rows it never saw:
        # a fair comparison, as on a real user's machine.
        fp = cls.model_dir / 'zari_forest.json'
        if fp.exists():
            f = json.loads(fp.read_text(encoding='utf-8'))
            f['trained_at'] = (DATA_START + timedelta(days=OLD_DAYS)).isoformat()
            fp.write_text(json.dumps(f), encoding='utf-8')
        settings = root / 'zari_settings.json'
        settings.write_text(json.dumps({'max_preload_apps': 2}), encoding='utf-8')
        cls.proc2 = subprocess.run(
            [sys.executable, str(SCRIPTS / 'auto_retrain_service.py'),
             '--sqlite', str(cls.db), '--model-dir', str(cls.model_dir),
             '--status-path', str(cls.status), '--no-sync', '--skip-keras',
             '--no-multiuser', '--min-rows', '100', '--settings', str(settings),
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

    def test_second_run_is_compared_with_the_installed_model(self):
        self.assertEqual(self.proc2.returncode, 0, self.proc2.stdout[-3000:] + self.proc2.stderr[-3000:])
        m = json.loads(self.status.read_text(encoding='utf-8'))['metrics']
        self.assertIn('incumbent', m)
        self.assertEqual(m['compare_rows'], m['test_rows'])   # every test row is newer than the installed model
        # Fair fight on the same unseen rows: whichever model the check picks must be the better one.
        n, o = m['rf_on_compare']['top_k'][1], m['incumbent']['top_k'][1]   # 2 preloads
        self.assertIn('kept the installed model' if n + 1e-9 < o else ': installed', m['install_decision'])
        self.assertIn('2 preloads', m['install_decision'])           # user's preload count from settings

    def test_top_k_is_reported_for_every_preload_count(self):
        rf = json.loads(self.status.read_text(encoding='utf-8'))['metrics']['rf']
        self.assertEqual(len(rf['top_k']), ars.MAX_SLOTS)
        self.assertEqual(rf['top_k'][0], rf['top1'])
        self.assertEqual(rf['top_k'][2], rf['top3'])
        self.assertEqual(rf['top_k'], sorted(rf['top_k']))

    def test_forest_export_matches_sklearn(self):
        forest = json.loads((self.model_dir / 'zari_forest.json').read_text(encoding='utf-8'))
        self.assertEqual(forest['format'], ars.FOREST_FORMAT)
        self.assertEqual(forest['n_features'], 14)
        self.assertGreater(len(forest['parity']), 0)
        for row in forest['parity']:
            np.testing.assert_allclose(forest_predict(forest, row['x']), row['proba'], atol=1e-5)


class InstallCheckTest(unittest.TestCase):
    def test_too_few_unseen_rows_installs_the_new_model(self):
        keep, why = ars.keep_incumbent({'rf': {'top_k': [.5] * 5}, 'compare_rows': 3}, 2)
        self.assertFalse(keep)
        self.assertIn('too few newer rows', why)

    def test_new_model_installed_when_nothing_to_compare(self):
        keep, why = ars.keep_incumbent({'rf': {'top_k': [.5, .6, .7, .8, .9]}}, 3)
        self.assertFalse(keep)
        self.assertIn('no comparable', why)

    def test_uses_the_users_preload_count(self):
        new = {'top_k': [.50, .70, .80, .85, .90]}
        m = {'rf': new, 'rf_on_compare': new, 'incumbent': {'top_k': [.60, .65, .75, .80, .90]}}
        self.assertTrue(ars.keep_incumbent(m, 1)[0])    # first guess: 50% < 60% -> keep installed
        self.assertFalse(ars.keep_incumbent(m, 2)[0])   # 2 preloads: 70% >= 65% -> install new
        self.assertFalse(ars.keep_incumbent(m, 5)[0])   # tie -> install new

    def test_kept_status_reports_the_installed_model(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / 'training_status.json'
            p.write_text(json.dumps({'version': '1.4'}), encoding='utf-8')
            m = {'rf': {'top1': .45, 'top_k': [.45]}, 'rf_on_compare': {'top1': .4, 'top_k': [.4]},
                 'incumbent': {'top1': .6, 'top_k': [.6]}}
            ars.write_kept_status(p, m, 'kept', 100, 'personal_only')
            s = json.loads(p.read_text(encoding='utf-8'))
            self.assertEqual(s['version'], '1.4')
            self.assertEqual(s['accuracy'], .6)
            self.assertEqual(s['metrics']['rf']['top1'], .6)
            self.assertEqual(s['metrics']['candidate']['top1'], .4)
            self.assertTrue(s['kept_previous_model'])

    def test_preload_slots_reads_and_clamps_the_setting(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / 's.json'
            self.assertEqual(ars.preload_slots(p), 3)                       # missing file -> default
            p.write_text(json.dumps({'max_preload_apps': 9}), encoding='utf-8')
            self.assertEqual(ars.preload_slots(p), ars.MAX_SLOTS)
            p.write_text(json.dumps({'max_preload_apps': 1}), encoding='utf-8')
            self.assertEqual(ars.preload_slots(p), 1)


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
