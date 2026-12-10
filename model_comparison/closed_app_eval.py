"""
closed_app_eval.py - Which inputs help ZARI's Random Forest guess the next app the user OPENS?

Scored only on closed-app launches: switches to an app that was not open just before (ZARI never
preloads an open app, so those are the only switches it can help with). Open apps are also removed
from every model's guesses before scoring, like the engine does.

Inputs tested, added one at a time to the 14 context inputs:
  + last app        the app being left (prev_app)
  + last 2 apps     ... and the one before it (prev_app_2)
  + dwell_sec       seconds spent in the app being left
  + open-app flags  which apps are already open (one 0/1 input per app)
Compared with ZARI's live model today: the forest trained on snapshots with the 14 context inputs.

Data: real app switches (scripts/auto_retrain_service.load_switch_events), cleaned like the retrain.
Tests: the newest 7 days, and 5 rolling time splits (train on the past, test on the future).
Run (from the project root):  python model_comparison/closed_app_eval.py
Writes: model_comparison/results/closed_app_eval.md (aggregate scores only).
"""
import logging
import sys
import warnings
from datetime import datetime
from pathlib import Path

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'scripts'))
import auto_retrain_service as zari  # noqa: E402

from sklearn.ensemble import RandomForestClassifier  # noqa: E402
from sklearn.model_selection import TimeSeriesSplit  # noqa: E402

zari.log.setLevel(logging.WARNING)
warnings.filterwarnings('ignore')

TODAY = "ZARI today (snapshot-trained forest, context only)"
VARIANTS = {
    'Context only (switch-trained)':          (),
    '+ last app':                             ('prev1',),
    '+ last 2 apps':                          ('prev1', 'prev2'),
    '+ last 2 apps + dwell_sec':              ('prev1', 'prev2', 'dwell'),
    '+ last 2 apps + open-app flags':         ('prev1', 'prev2', 'open'),
    '+ last 2 apps + dwell_sec + open flags': ('prev1', 'prev2', 'dwell', 'open'),
}


def load():
    ev = zari.load_switch_events(zari.PERSONAL_DB, 10)
    ev = zari.build_labels(zari.normalize_clean(ev), 10, uninstalled=zari.load_uninstalled_labels())
    ev['_ts'] = pd.to_datetime(ev['captured_at'], format='mixed')
    ev = ev.sort_values('_ts', kind='stable').reset_index(drop=True)
    snaps = zari.build_labels(zari.deduplicate(zari.normalize_clean(zari.load_all(zari.DEFAULT_DB_DIR, False))),
                              10, uninstalled=zari.load_uninstalled_labels())
    snaps['_ts'] = pd.to_datetime(snaps['captured_at'], errors='coerce', format='mixed')
    return ev, snaps.dropna(subset=['_ts']).sort_values('_ts', kind='stable').reset_index(drop=True)


def blocks(ev, labels):
    onehot = lambda col: np.stack([(ev[col] == l).to_numpy() for l in labels], axis=1).astype(np.float32)
    open_sets = ev['open_apps'].fillna('').str.split('|')
    return {'ctx': zari._context_features(ev), 'prev1': onehot('prev_app'), 'prev2': onehot('prev_app_2'),
            'dwell': (np.clip(ev['dwell_sec'].to_numpy(float), 0, 3600) / 3600)[:, None].astype(np.float32),
            'open': np.array([[l in s for l in labels] for s in open_sets], dtype=np.float32)}


def score(p, model_labels, ev_te):
    """Top-1 / top-3 on closed-app launches, after removing apps that are open (ZARI's rule)."""
    hits1 = hits3 = n = 0
    for row, (label, open_s) in enumerate(zip(ev_te['label'], ev_te['open_apps'].fillna(''))):
        open_set = set(open_s.split('|'))
        if label in open_set:
            continue                                   # switch to an already-open app: not a launch
        n += 1
        ranked = [model_labels[i] for i in np.argsort(-p[row]) if model_labels[i] not in open_set]
        hits1 += label in ranked[:1]
        hits3 += label in ranked[:3]
    return (hits1 / n, hits3 / n, n) if n else (np.nan, np.nan, 0)


def rf():
    return RandomForestClassifier(n_jobs=-1, **zari.RF_PARAMS)


def run(ev, snaps, B, labels, tr, te):
    ev_tr, ev_te = ev.iloc[tr], ev.iloc[te]
    out = {}
    # ZARI today: the snapshot forest, trained on snapshots older than the test period.
    s_tr = snaps[snaps['_ts'] < ev_te['_ts'].min()]
    m = rf().fit(zari.build_features(s_tr), s_tr['label'], sample_weight=zari.recency_weights(s_tr))
    out[TODAY] = score(m.predict_proba(zari._context_features(ev_te)), list(m.classes_), ev_te)
    for name, parts in VARIANTS.items():
        X = np.hstack([B['ctx']] + [B[k] for k in parts])
        m = rf().fit(X[tr], ev_tr['label'], sample_weight=zari.recency_weights(ev_tr))
        out[name] = score(m.predict_proba(X[te]), list(m.classes_), ev_te)
    return out


def main():
    ev, snaps = load()
    labels = sorted(ev['label'].unique())
    B = blocks(ev, labels)
    closed = sum(l not in set(o.split('|')) for l, o in zip(ev['label'], ev['open_apps'].fillna('')))
    te_mask = (ev['_ts'] > ev['_ts'].max() - pd.Timedelta(days=7)).to_numpy()
    holdout = run(ev, snaps, B, labels, np.flatnonzero(~te_mask), np.flatnonzero(te_mask))
    runs = [run(ev, snaps, B, labels, tr, te) for tr, te in TimeSeriesSplit(n_splits=5).split(np.arange(len(ev)))]

    pc = lambda v: f'{v * 100:.1f} %'
    L = [f'# Closed-app launches: which inputs help ({datetime.now():%Y-%m-%d %H:%M})', '',
         f'{len(ev):,} real app switches ({closed} were launches of an app that was not open), {len(labels)} apps, '
         f'{ev["_ts"].min():%Y-%m-%d} to {ev["_ts"].max():%Y-%m-%d}. Scored only on those launches, open apps removed '
         f'from the guesses. Hold-out: newest 7 days ({holdout[TODAY][2]} launches). Rolling: 5 time splits '
         f'({sum(r[TODAY][2] for r in runs)} launches, row-weighted mean ± swing).', '',
         '| Inputs | Top-1 hold-out | Top-1 rolling | Top-3 hold-out | Top-3 rolling |', '|---|---|---|---|---|']
    for name in [TODAY] + list(VARIANTS):
        h = holdout[name]
        w = np.array([r[name][2] for r in runs], float)
        r1, r3 = (np.array([r[name][i] for r in runs]) for i in (0, 1))
        m1, m3 = np.average(r1, weights=w), np.average(r3, weights=w)
        L.append(f'| {name} | {pc(h[0])} | {pc(m1)} ± {r1.std() * 100:.1f} | {pc(h[1])} | {pc(m3)} ± {r3.std() * 100:.1f} |')
    text = '\n'.join(L) + '\n'
    (HERE / 'results').mkdir(exist_ok=True)
    (HERE / 'results' / 'closed_app_eval.md').write_text(text, encoding='utf-8')
    print(text)


if __name__ == '__main__':
    main()
