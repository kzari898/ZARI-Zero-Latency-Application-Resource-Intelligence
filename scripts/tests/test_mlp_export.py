"""
mlp_to_dict(): the Keras network is exported for the C# MlpModel (the
forest's checker / backup). Uses a stand-in object with the Keras layer API,
so the test runs without TensorFlow (CI does not install it).

Run:  python -m unittest discover -s scripts/tests -v
"""
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import auto_retrain_service as ars  # noqa: E402


class _Dense:
    def __init__(self, w, b, act):
        self._w, self._b, self._act = w, b, act

    def get_weights(self):
        return [self._w, self._b]   # Keras layout: kernel [in, out], bias [out]

    def get_config(self):
        return {'activation': self._act}


_Dense.__name__ = 'Dense'


class _Dropout:
    pass


class _FakeKeras:
    def __init__(self, rng):
        self.layers = [_Dense(rng.normal(size=(12, 5)).astype(np.float32), np.zeros(5, np.float32), 'relu'),
                       _Dropout(),
                       _Dense(rng.normal(size=(5, 3)).astype(np.float32), np.ones(3, np.float32) * 0.1, 'softmax')]
        self.input_shape = (None, 12)

    def predict(self, x, verbose=0):
        a = x.astype(np.float64)
        for l in self.layers:
            if isinstance(l, _Dropout):
                continue
            w, b = l.get_weights()
            z = a @ w + b
            a = np.maximum(z, 0) if l.get_config()['activation'] == 'relu' else \
                np.exp(z - z.max(1, keepdims=True)) / np.exp(z - z.max(1, keepdims=True)).sum(1, keepdims=True)
        return a


class MlpExportTests(unittest.TestCase):
    def test_layout_matches_the_csharp_loader(self):
        rng = np.random.default_rng(0)
        km = _FakeKeras(rng)
        X = rng.random((10, 12)).astype(np.float32)
        d = ars.mlp_to_dict(km, {0: 'edge', 1: 'vs code', 2: 'spotify'}, 3,
                            {'keras_tflite': {'top1': 0.8}}, X)

        self.assertEqual(d['format'], 'zari-mlp-v1')
        self.assertEqual(d['n_features'], 12)
        self.assertEqual(d['labels'], ['edge', 'vs code', 'spotify'])
        self.assertEqual([l['activation'] for l in d['layers']], ['relu', 'softmax'])   # Dropout skipped
        self.assertEqual(np.array(d['layers'][0]['weights']).shape, (5, 12))            # stored [out][in]
        self.assertEqual(d['metrics'], {'top1': 0.8})
        self.assertEqual(len(d['parity']), 10)

        # Re-running the exported weights reproduces the parity outputs.
        for row in d['parity']:
            a = np.array(row['x'])
            for l in d['layers']:
                z = np.array(l['weights']) @ a + np.array(l['bias'])
                a = np.maximum(z, 0) if l['activation'] == 'relu' else np.exp(z - z.max()) / np.exp(z - z.max()).sum()
            np.testing.assert_allclose(a, row['proba'], atol=1e-5)


if __name__ == '__main__':
    unittest.main()


class UninstalledAppsTests(unittest.TestCase):
    def test_only_confirmed_removals_are_dropped(self):
        import json
        import tempfile
        import pandas as pd
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / 'installed_apps.json'
            p.write_text(json.dumps({'labels': {
                'spotify': {'status': 'uninstalled'},
                'vs code': {'status': 'installed'},
                'gun': {'status': 'not_found'},
            }}), encoding='utf-8')
            gone = ars.load_uninstalled_labels(p)
            self.assertEqual(gone, {'spotify'})
            self.assertEqual(ars.load_uninstalled_labels(Path(tmp) / 'missing.json'), set())

            df = pd.DataFrame({'foreground_apps': ['Spotify'] * 20 + ['Code'] * 20 + ['gun'] * 20})
            out = ars.build_labels(df, 5, uninstalled=gone)
            self.assertEqual(sorted(out['label'].unique()), ['gun', 'vs code'])
