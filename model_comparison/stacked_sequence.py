"""
stacked_sequence.py - A stacked ensemble with app-sequence history, tested on real app switches.

Every model gets the "single addition": the apps used before each switch in the same session.
  CatBoost         - the history as app names (CatBoost's own categorical handling)
  LightGBM         - context/hardware inputs + history (one-hot)
  XGBoost          - the same inputs as LightGBM
  1D-CNN + BiGRU   - reads the last 8 apps in order (app embeddings) + the context inputs
  Logistic Regression (meta-learner) - final judge on the four models' probabilities.
    Blending, in time order: the four are trained on the first 80 % of the training period, the judge learns
    from their predictions on the last 20 %, then the four are retrained on the whole training period.

Compared on the same rows with: ZARI's Random Forest today (context only), the forest + history,
a plain average of the four, each of the four alone, and "the app most often opened after this one".

Data: one row per real switch to a different app (ContextLogs, scripts/auto_retrain_service.load_switch_events),
not snapshots: in snapshots the previous row is nearly always the same app, which would leak the answer.
Tests (train on the past, test on the future): the newest 7 days, and 5 rolling time splits.
Score: was the next app among the model's top 1 / 3 / 5.

Run (from the project root):  python model_comparison/stacked_sequence.py
Writes: model_comparison/results/stacked_sequence.md (aggregate scores only).
"""
import logging
import os
import sys
import warnings
from datetime import datetime
from pathlib import Path

import numpy as np
import pandas as pd

os.environ.setdefault('TF_CPP_MIN_LOG_LEVEL', '3')
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'scripts'))
import auto_retrain_service as zari  # noqa: E402  (same data pipeline as production)

from catboost import CatBoostClassifier  # noqa: E402
from lightgbm import LGBMClassifier  # noqa: E402
from sklearn.ensemble import RandomForestClassifier  # noqa: E402
from sklearn.linear_model import LogisticRegression  # noqa: E402
from sklearn.model_selection import TimeSeriesSplit  # noqa: E402
from xgboost import XGBClassifier  # noqa: E402
import tensorflow as tf  # noqa: E402
from tensorflow import keras  # noqa: E402
from tensorflow.keras import layers  # noqa: E402

zari.log.setLevel(logging.WARNING)
tf.get_logger().setLevel('ERROR')
warnings.filterwarnings('ignore')

SEQ = 8    # apps the CNN + BiGRU reads
HIST = 3   # apps the tree models get (most recent first)
KS = (1, 3, 5)


# ── Data ─────────────────────────────────────────────────────────────────────

def load():
    ev = zari.load_switch_events(zari.PERSONAL_DB, 10)
    if len(ev) < 200:
        sys.exit(f'Only {len(ev)} app switches logged - not enough to compare.')
    ev['_ts'] = pd.to_datetime(ev['captured_at'], format='mixed')
    ev = ev.sort_values('_ts', kind='stable').reset_index(drop=True)
    hist, buf = [], []
    for prev, app in zip(ev['prev_app'], ev['label']):
        if prev == 'none':          # session start (10+ min gap): no history
            buf = []
        hist.append((['none'] * SEQ + buf)[-SEQ:][::-1])   # most recent first
        buf.append(app)
    H = np.array(hist)
    assert (H[:, 0] == ev['prev_app'].to_numpy()).all(), 'history must start with the app being left'
    return ev, H


def build_inputs(ev, H, classes):
    vocab = ['none'] + list(classes)
    vid = {a: i for i, a in enumerate(vocab)}
    ctx = np.hstack([zari._context_features(ev),
                     zari.normalise(ev['dwell_sec'].astype(float) / 60, 0, 60).to_numpy()[:, None]]).astype(np.float32)
    onehot = np.hstack([(H[:, j:j + 1] == np.array(vocab)).astype(np.float32) for j in range(HIST)])
    cat = pd.DataFrame(ctx, columns=[f'c{i}' for i in range(ctx.shape[1])])
    for j in range(HIST):
        cat[f'app_{j + 1}_back'] = H[:, j]
    seq = np.vectorize(vid.get)(H[:, ::-1]).astype(np.int32)   # oldest -> newest for the GRU
    return {'ctx14': ctx[:, :14], 'ctx': ctx, 'tab': np.hstack([ctx, onehot]), 'cat': cat, 'seq': seq,
            'n_vocab': len(vocab)}


# ── Models: each fit(I, tr, y, w) returns predict(te) -> probabilities over all classes ──

def _cols(model_classes, p, n):
    out = np.zeros((len(p), n))
    out[:, np.asarray(model_classes, dtype=int)] = p
    return out


def fit_rf(key):
    def fit(I, tr, y, w, n):
        m = RandomForestClassifier(n_jobs=-1, **zari.RF_PARAMS).fit(I[key][tr], y[tr], sample_weight=w)
        return lambda te: _cols(m.classes_, m.predict_proba(I[key][te]), n)
    return fit


def fit_lgbm(I, tr, y, w, n):
    m = LGBMClassifier(n_estimators=300, learning_rate=0.05, num_leaves=15, min_child_samples=10,
                       subsample=0.8, subsample_freq=1, colsample_bytree=0.8, random_state=42,
                       n_jobs=-1, verbose=-1).fit(I['tab'][tr], y[tr], sample_weight=w)
    return lambda te: _cols(m.classes_, m.predict_proba(I['tab'][te]), n)


def fit_xgb(I, tr, y, w, n):
    seen, yi = np.unique(y[tr], return_inverse=True)   # XGBoost needs labels 0..k-1
    m = XGBClassifier(n_estimators=300, learning_rate=0.05, max_depth=4, subsample=0.8, colsample_bytree=0.8,
                      tree_method='hist', random_state=42, n_jobs=-1).fit(I['tab'][tr], yi, sample_weight=w)
    return lambda te: _cols(seen, m.predict_proba(I['tab'][te]), n)


def fit_cat(I, tr, y, w, n):
    cats = [c for c in I['cat'].columns if c.startswith('app_')]
    m = CatBoostClassifier(iterations=300, learning_rate=0.1, depth=5, random_seed=42, thread_count=-1,
                           verbose=0, cat_features=cats).fit(I['cat'].iloc[tr], y[tr], sample_weight=w)
    return lambda te: _cols(m.classes_, m.predict_proba(I['cat'].iloc[te]), n)


def fit_gru(I, tr, y, w, n):
    keras.utils.set_random_seed(42)
    seq_in, ctx_in = keras.Input((SEQ,), dtype='int32'), keras.Input((I['ctx'].shape[1],))
    x = layers.Embedding(I['n_vocab'], 16)(seq_in)
    x = layers.Conv1D(32, 3, padding='same', activation='relu')(x)      # local patterns: "A then B"
    x = layers.Bidirectional(layers.GRU(32))(x)                          # the whole recent rhythm
    x = layers.Concatenate()([x, ctx_in])
    x = layers.Dropout(0.3)(layers.Dense(64, activation='relu')(x))
    m = keras.Model([seq_in, ctx_in], layers.Dense(n, activation='softmax')(x))
    m.compile('adam', 'sparse_categorical_crossentropy')
    m.fit([I['seq'][tr], I['ctx'][tr]], y[tr], sample_weight=w, epochs=80, batch_size=32, verbose=0,
          validation_split=0.15,
          callbacks=[keras.callbacks.EarlyStopping(patience=10, restore_best_weights=True)])
    return lambda te: m.predict([I['seq'][te], I['ctx'][te]], verbose=0)


BASES = {'CatBoost': fit_cat, 'LightGBM': fit_lgbm, 'XGBoost': fit_xgb, '1D-CNN + BiGRU': fit_gru}


def markov(I, tr, y, w, n, H, vid):
    """The app most often opened after the one being left (overall share when that app is new)."""
    counts = np.ones((n + 1, n)) * 1e-3
    prev = np.array([vid[a] for a in H[:, 0]])
    np.add.at(counts, (prev[tr], y[tr]), 1)
    counts += np.bincount(y[tr], minlength=n) * 1e-2
    return lambda te: counts[prev[te]] / counts[prev[te]].sum(axis=1, keepdims=True)


# ── One test: train on tr, score on te ───────────────────────────────────────

def topk(p, y_true):
    order = np.argsort(-p, axis=1)
    return [float(np.mean([y_true[i] in order[i, :k] for i in range(len(y_true))])) for k in KS]


def run_block(ev, I, y, tr, te, n, H, vid):
    w = lambda idx: zari.recency_weights(ev.iloc[idx])
    probs = {}
    probs["Random Forest (ZARI today, no history)"] = fit_rf('ctx14')(I, tr, y, w(tr), n)(te)
    probs['Random Forest + history'] = fit_rf('tab')(I, tr, y, w(tr), n)(te)
    probs['Most common next app after this one'] = markov(I, tr, y, None, n, H, vid)(te)
    base_te = {}
    for name, fit in BASES.items():
        base_te[name] = probs[name] = fit(I, tr, y, w(tr), n)(te)
    probs['Average of the four'] = sum(base_te.values()) / len(base_te)

    # Stack: the four on the first 80 % of training, the judge on their predictions for the last 20 %.
    cut = int(len(tr) * 0.8)
    a, b = tr[:cut], tr[cut:]
    meta_X = np.hstack([fit(I, a, y, w(a), n)(b) for fit in BASES.values()])
    judge = LogisticRegression(max_iter=3000, C=1.0).fit(meta_X, y[b])
    probs['Stack: four models + Logistic Regression judge'] = _cols(
        judge.classes_, judge.predict_proba(np.hstack(list(base_te.values()))), n)
    return {name: topk(p, y[te]) for name, p in probs.items()}


def main():
    ev, H = load()
    classes = np.array(sorted(ev['label'].unique()))
    y = np.searchsorted(classes, ev['label'].to_numpy())
    vid = {a: i for i, a in enumerate(['none'] + list(classes))}
    I = build_inputs(ev, H, classes)
    n = len(classes)
    starts = int((ev['prev_app'] == 'none').sum())
    print(f'{len(ev):,} app switches, {n} apps, {starts} sessions, '
          f'{ev["_ts"].min():%Y-%m-%d} to {ev["_ts"].max():%Y-%m-%d}')

    te_mask = (ev['_ts'] > ev['_ts'].max() - pd.Timedelta(days=7)).to_numpy()
    holdout = run_block(ev, I, y, np.flatnonzero(~te_mask), np.flatnonzero(te_mask), n, H, vid)
    print(f'hold-out: train {int((~te_mask).sum())}, test {int(te_mask.sum())} (newest 7 days)')

    runs = [run_block(ev, I, y, tr, te, n, H, vid)
            for tr, te in TimeSeriesSplit(n_splits=5).split(np.arange(len(ev)))]
    rolling = {k: (np.mean([r[k] for r in runs], axis=0), np.std([r[k] for r in runs], axis=0)) for k in runs[0]}

    names = sorted(holdout, key=lambda k: -(holdout[k][1] + rolling[k][0][1]))
    pc = lambda v: f'{v * 100:.1f} %'
    L = [f'# Stacked ensemble with app-sequence history ({datetime.now():%Y-%m-%d %H:%M})', '',
         f'{len(ev):,} real app switches, {n} apps ({", ".join(classes)}), {starts} sessions, '
         f'{ev["_ts"].min():%Y-%m-%d} to {ev["_ts"].max():%Y-%m-%d}. Next app = the app switched to. '
         f'Hold-out: newest 7 days ({int(te_mask.sum())} switches). Rolling: 5 time splits (mean ± swing).', '',
         '| Model | Top-1 hold-out | Top-1 rolling | Top-3 hold-out | Top-3 rolling | Top-5 hold-out | Top-5 rolling |',
         '|---|---|---|---|---|---|---|']
    for k in names:
        h, (m, s) = holdout[k], rolling[k]
        L.append(f'| {k} | ' + ' | '.join(f'{pc(h[i])} | {pc(m[i])} ± {s[i] * 100:.1f}' for i in range(3)) + ' |')
    text = '\n'.join(L) + '\n'
    (HERE / 'results').mkdir(exist_ok=True)
    (HERE / 'results' / 'stacked_sequence.md').write_text(text, encoding='utf-8')
    print(text)


if __name__ == '__main__':
    main()
