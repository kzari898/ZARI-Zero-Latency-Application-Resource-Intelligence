"""
Self-check for the retraining test split and recency weights (auto_retrain_service.py).
Run:  python scripts/test_retrain_split.py   (plain asserts, no pytest needed)
"""
import logging
import sys
from pathlib import Path

import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent))
import auto_retrain_service as z  # noqa: E402

z.log.setLevel(logging.WARNING)
NOW = pd.Timestamp('2026-11-30T12:00:00Z')


def frame(days: int, per_day: int) -> pd.DataFrame:
    rows = [NOW - pd.Timedelta(days=d, minutes=m) for d in range(days) for m in range(per_day)]
    return pd.DataFrame({'captured_at': [r.isoformat() for r in rows], 'label': ['edge'] * len(rows)})


def main():
    # Enough history: the test set is exactly the newest 7 days, and the training set is older.
    tr, te, method = z.split_train_test(frame(60, 30))
    assert method == 'chronological' and len(te) == 7 * 30, (method, len(te))
    assert pd.to_datetime(tr['captured_at']).max() < pd.to_datetime(te['captured_at']).min()
    # Too few rows in the window (7 < 100): falls back to the newest 20 %.
    assert len(z.split_train_test(frame(60, 1))[1]) == 12
    # Window holds more than half the data: falls back to the newest 20 %.
    assert len(z.split_train_test(frame(8, 30))[1]) == 48
    # A row 7 days older than the newest counts half; the newest counts fully.
    w = sorted(z.recency_weights(frame(15, 1)))
    assert abs(w[-1] - 1) < 1e-9 and abs(w[-8] - 0.5) < 1e-6
    print('retrain split + recency checks passed')


if __name__ == '__main__':
    main()
