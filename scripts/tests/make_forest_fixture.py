"""
Regenerate ZariBackend.Tests/Fixtures/forest_fixture.json: a small forest
trained on synthetic data, with sklearn predict_proba parity rows. The C#
tests check that ForestModel reproduces those probabilities.

Run:  python scripts/tests/make_forest_fixture.py
"""
import json
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))

import auto_retrain_service as ars  # noqa: E402
from test_retrain_pipeline import make_synthetic_db  # noqa: E402

OUT = HERE.parents[1] / 'ZariBackend.Tests' / 'Fixtures' / 'forest_fixture.json'


def main():
    from sklearn.ensemble import RandomForestClassifier
    with tempfile.TemporaryDirectory() as tmp:
        db = Path(tmp) / 'zari.db'
        make_synthetic_db(db, days=10)
        ars.PERSONAL_DB = db
        df = ars.load_all(Path(tmp), multiuser=False, personal_csv=False)
        df = ars.build_labels(ars.deduplicate(ars.normalize_clean(df)), 5)
    labels = sorted(df['label'].unique())
    idx2label = dict(enumerate(labels))
    y = df['label'].map({l: i for i, l in idx2label.items()}).values
    X = ars.build_features(df)
    clf = RandomForestClassifier(n_estimators=8, max_depth=6, random_state=1, class_weight='balanced')
    clf.fit(X, y)
    forest = ars.forest_to_dict(clf, idx2label, {'note': 'test fixture'}, X[::7])

    # Train/serve feature parity: raw rows (incl. missing values) and what
    # build_features() makes of them. C# FeatureVector.Build must match.
    import pandas as pd
    raw = pd.DataFrame([
        dict(captured_at='2026-11-09 09:30:00', hour_of_day=9, day_of_week=1, is_weekend=0,
             wifi_connected=1, wifi_signal_dbm=-55, bluetooth_enabled=1, bluetooth_device_count=2,
             battery_percent=64, is_charging=0, cpu_temperature_c=52.5, ram_usage_percent=71.2,
             foreground_app_count=4),
        dict(captured_at='2026-11-15 23:05:00', hour_of_day=23, day_of_week=7, is_weekend=1,
             wifi_connected=0, wifi_signal_dbm=None, bluetooth_enabled=0, bluetooth_device_count=0,
             battery_percent=100, is_charging=1, cpu_temperature_c=None, ram_usage_percent=12,
             foreground_app_count=60),
    ])
    raw['wifi_signal_dbm'] = pd.to_numeric(raw['wifi_signal_dbm']).fillna(-80)
    raw['cpu_temperature_c'] = pd.to_numeric(raw['cpu_temperature_c']).fillna(45.0)
    feats = ars.build_features(raw)
    forest['feature_checks'] = [
        {'raw': {k: (None if pd.isna(v) else v) for k, v in r.items()},
         'expected': [float(v) for v in f]}
        for r, f in zip(raw.to_dict('records'), feats)
    ]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(forest, separators=(',', ':')), encoding='utf-8')
    print(f'wrote {OUT} ({OUT.stat().st_size // 1024} KB, {len(forest["parity"])} parity rows)')


if __name__ == '__main__':
    main()
