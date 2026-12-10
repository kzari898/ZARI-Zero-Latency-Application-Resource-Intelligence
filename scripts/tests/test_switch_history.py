"""Switch-event rows and the last-2-apps features.
Same sequence as ZariBackend.Tests/SwitchHistoryTests.cs, so training and the live engine agree."""
import sys
import unittest
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import auto_retrain_service as zari  # noqa: E402

T0 = pd.Timestamp('2026-12-10 09:00:00')
KNOWN = {'edge', 'vs code', 'spotify'}


class SwitchHistoryTest(unittest.TestCase):
    def setUp(self):
        logs = pd.DataFrame({
            'ts':  [T0 + pd.Timedelta(minutes=m) for m in (0, 1, 2, 3, 4, 19)],
            'app': ['edge', 'file explorer', 'vs code', 'vs code', 'spotify', 'edge'],
            'open': [frozenset(s) for s in ({'edge'}, {'edge', 'file explorer'}, {'edge', 'vs code'},
                                            {'edge', 'vs code', 'spotify'}, {'edge', 'vs code', 'spotify'}, {'edge'})],
        })
        self.ev = zari._switches(logs, lambda a: a in KNOWN)

    def test_rows_carry_the_last_two_apps_and_reset_after_a_gap(self):
        self.assertEqual(list(self.ev['label']), ['edge', 'vs code', 'spotify', 'edge'])
        self.assertEqual(list(self.ev['prev_app']), ['none', 'edge', 'vs code', 'none'])
        self.assertEqual(list(self.ev['prev_app_2']), ['none', 'none', 'edge', 'none'])

    def test_dwell_and_open_apps_before_the_switch(self):
        self.assertEqual(list(self.ev['dwell_sec']), [0.0, 120.0, 120.0, 0.0])
        # spotify was already open in the row before its switch; edge/vs code apps open before each switch
        self.assertEqual(list(self.ev['open_apps']), ['', 'edge', 'edge|spotify|vs code', 'edge|spotify|vs code'])

    def test_features_are_context_then_last_app_then_the_one_before(self):
        df = pd.DataFrame({'hour_of_day': [9], 'day_of_week': [3], 'is_weekend': [0], 'wifi_connected': [1],
                           'wifi_signal_dbm': [-60], 'bluetooth_enabled': [0], 'bluetooth_device_count': [0],
                           'battery_percent': [80], 'is_charging': [1], 'cpu_temperature_c': [50],
                           'ram_usage_percent': [40], 'prev_app': ['vs code'], 'prev_app_2': ['edge']})
        X = zari.build_features(df, ['edge', 'spotify', 'vs code'])
        self.assertEqual(X.shape, (1, 20))
        np.testing.assert_array_equal(X[0, 14:], [0, 0, 1, 1, 0, 0])
        np.testing.assert_array_equal(X[0, :14], zari.build_features(df)[0])


if __name__ == '__main__':
    unittest.main()
