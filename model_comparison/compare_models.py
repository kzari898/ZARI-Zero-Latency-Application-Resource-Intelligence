"""
compare_models.py - Which model should ZARI use to predict the next app?

ZARI runs a Random Forest with a neural network as its second opinion (the network learns by
copying the forest; when its top app differs, it takes the forest's last preload slot).
This script compares that pair with eight standard models, each used the way ZARI would use
it: same data, cleaning, labels, 14 features, recent-day weights (where the model supports
them) and the same preload rule (top apps that are at least 10 % likely).

Three tests, all train on the past and test on the future:
  1. Hold-out: the newest 7 days, like the real retraining's install check.
  2. Rolling check: 5 time splits, so one lucky period cannot decide.
  3. Real use: retrained once a week like the engine, predicting the following week.

Run (from the project root):  python model_comparison/compare_models.py
Writes: model_comparison/results/results.json, results.md, report.html
Only aggregate scores are written; no snapshot rows leave the machine.
"""
import html
import inspect
import json
import logging
import pickle
import sys
import time
import warnings
from datetime import datetime
from pathlib import Path

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'scripts'))
import auto_retrain_service as zari  # noqa: E402  (same pipeline as production)

from sklearn.ensemble import ExtraTreesClassifier, HistGradientBoostingClassifier, RandomForestClassifier  # noqa: E402
from sklearn.linear_model import LogisticRegression  # noqa: E402
from sklearn.model_selection import TimeSeriesSplit  # noqa: E402
from sklearn.naive_bayes import GaussianNB  # noqa: E402
from sklearn.neighbors import KNeighborsClassifier  # noqa: E402
from sklearn.neural_network import MLPClassifier  # noqa: E402
from sklearn.svm import SVC  # noqa: E402
from sklearn.tree import DecisionTreeClassifier  # noqa: E402
from catboost import CatBoostClassifier  # noqa: E402
from lightgbm import LGBMClassifier  # noqa: E402
from xgboost import XGBClassifier  # noqa: E402

zari.log.setLevel(logging.WARNING)
warnings.filterwarnings('ignore')

SELECTED = 'Random Forest + neural network (ZARI)'
RF_ALONE = 'Random Forest alone'
NN_ALONE = "ZARI's neural network alone"
RF_LGBM = "Random Forest + LightGBM (in the network's place)"
FLOOR = 0.10   # ZariBackend/PreloadPlanner.cs NoiseFloor: a pick under 10 % is never preloaded

FEATURES = ['hour', 'day of week', 'weekend', 'wifi connected', 'wifi signal', 'bluetooth on',
            'bluetooth devices', 'battery %', 'charging', 'cpu temperature', 'ram usage %',
            'open app count', 'hour (sin)', 'hour (cos)']

class IntLabels:
    """XGBoost only takes labels 0..n-1: map app names to numbers for it and back."""
    def __init__(self, model):
        self.model = model

    def fit(self, X, y, sample_weight=None):
        self.classes_, yi = np.unique(y, return_inverse=True)
        self.model.fit(X, yi, sample_weight=sample_weight)
        return self

    def predict_proba(self, X):
        return self.model.predict_proba(X)


OTHERS = {
    'LightGBM':               lambda: LGBMClassifier(n_estimators=300, learning_rate=0.05, num_leaves=31,
                                                     subsample=0.8, subsample_freq=1, colsample_bytree=0.8,
                                                     random_state=42, n_jobs=-1, verbose=-1),
    'XGBoost':                lambda: IntLabels(XGBClassifier(n_estimators=300, learning_rate=0.05, max_depth=6,
                                                              subsample=0.8, colsample_bytree=0.8, tree_method='hist',
                                                              random_state=42, n_jobs=-1)),
    'CatBoost':               lambda: CatBoostClassifier(iterations=300, learning_rate=0.1, depth=6, random_seed=42,
                                                         thread_count=-1, verbose=0),
    'Extra Trees':            lambda: ExtraTreesClassifier(n_estimators=200, max_depth=15, min_samples_leaf=5,
                                                           n_jobs=-1, random_state=42),
    'Gradient Boosting':      lambda: HistGradientBoostingClassifier(max_iter=200, random_state=42),
    'Decision Tree':          lambda: DecisionTreeClassifier(max_depth=15, min_samples_leaf=5, random_state=42),
    'Neural network (MLP, trained on its own)':
                              lambda: MLPClassifier(hidden_layer_sizes=(64, 32), max_iter=500, early_stopping=True,
                                                    random_state=42),
    'Logistic Regression':    lambda: LogisticRegression(max_iter=3000),
    'k-Nearest Neighbours':   lambda: KNeighborsClassifier(n_neighbors=15, weights='distance'),
    'Naive Bayes':            lambda: GaussianNB(),
    'SVM (RBF kernel)':       lambda: SVC(probability=True, random_state=42),
}

ENGINE_FIT = {
    SELECTED: 'yes (runs today, pure C#)', RF_ALONE: 'yes', NN_ALONE: 'yes',
    'Extra Trees': 'yes (same tree format)', 'Gradient Boosting': 'needs new C# code', 'Decision Tree': 'yes',
    'Neural network (MLP, trained on its own)': 'yes (same layer format)', 'Logistic Regression': 'easy to add',
    'k-Nearest Neighbours': 'must ship all training rows', 'Naive Bayes': 'easy to add',
    'SVM (RBF kernel)': 'must ship support vectors (your own snapshots)',
    'LightGBM': 'needs new C# code (boosted trees)', 'XGBoost': 'needs new C# code (boosted trees)',
    'CatBoost': 'needs new C# code (boosted trees)', RF_LGBM: 'needs new C# code for the LightGBM half',
}

# Why a model was not chosen (design facts only; its scores in the other tests are added from the data).
WHY_NOT = {
    RF_ALONE: 'It is the core of the selected pair, so choosing the pair keeps everything it does. In these tests the '
              'network adds almost nothing on top; its value is live: the engine scores both and switches to the '
              'network if the forest starts missing.',
    NN_ALONE: 'It is the other half of the selected pair. It learns only by copying the forest, so alone it can never '
              'be better informed than the forest it copies, and it cannot explain its picks.',
    'Extra Trees': 'Almost the same model as a Random Forest (random instead of best splits). It could run in the same '
                   'C# code, but it would replace the forest without a reliable gain.',
    'Gradient Boosting': 'One of the least stable models between periods, the slowest single model to retrain, and the engine '
                         'would need new C# code to run it.',
    'Decision Tree': 'A single tree over-fits the past; a forest exists to average that away.',
    'Neural network (MLP, trained on its own)': 'A network trained on its own cannot say why it picked an app, and ZARI '
                                                'already runs a network next to the forest.',
    'Logistic Regression': 'A straight-line model: it cannot learn combinations such as "home Wi-Fi AND evening", which '
                           'matter more as habits get more varied, and it cannot explain picks beyond one weight per input.',
    'k-Nearest Neighbours': 'It must ship every training snapshot to the engine (size and privacy), it cannot give recent '
                            'days more weight, and each prediction gets slower as data grows.',
    'Naive Bayes': 'It assumes time, day, Wi-Fi and battery are independent of each other, which they are not.',
    'SVM (RBF kernel)': 'It must ship its support vectors, which are a slice of your own snapshots, has no C# version in '
                        'the engine, and cannot say why it picked an app.',
}
WHY_NOT.update({
    'LightGBM': 'Boosted trees: the engine would need a new C# evaluator (many small trees per app, added up), and the '
                "app's in-app TFLite model would need a Dart replacement.",
    'XGBoost': 'Boosted trees like LightGBM, with the same new C# and Dart work, and a larger training install.',
    'CatBoost': "Built for many text-like (categorical) inputs; ZARI's 14 inputs are all numbers, and it needs the "
                'same new C# and Dart work as LightGBM.',
    RF_LGBM: 'Both halves are tree models, so they tend to miss the same cases; LightGBM here trains on the real labels '
             '(the network copies the forest), and the engine would need a C# LightGBM evaluator.',
})
TESTS = [('holdout', 'top_k', 'hold-out (newest 7 days)'), ('rolling', 'mean_top_k', 'rolling check'),
         ('weekly', 'top_k', 'weekly real use')]


def ranks(out):
    """Rank of every model in each test (1 = best, at the user's preload count) and the average rank."""
    k = out['data']['preload_slots'] - 1
    names = list(out['weekly'])
    per = {n: [] for n in names}
    for test, key, _ in TESTS:
        for n in names:
            per[n].append(1 + sum(out[test][m][key][k] > out[test][n][key][k] for m in names))
    return {n: (r, round(sum(r) / len(r), 2)) for n, r in per.items()}


def evidence(out, name):
    """'Hold-out 45.7 % (-1.4 pts), rolling check 75.1 % (-6.5 pts); average rank 5.0 vs 3.3.' for one model."""
    k = out['data']['preload_slots'] - 1
    rk = ranks(out)
    parts = []
    for test, key, label in TESTS[:2]:
        v, s = out[test][name][key][k], out[test][SELECTED][key][k]
        parts.append(f'{label} {v:.1%} ({(v - s) * 100:+.1f} pts)')
    return (f"In the other tests: {', '.join(parts)}. Average rank over all three tests: "
            f"{rk[name][1]:g} vs {rk[SELECTED][1]:g} for the selected pair.")


def load_data() -> pd.DataFrame:
    """Personal data, cleaned and labelled exactly like the engine's weekly retrain (--no-multiuser)."""
    df = zari.load_all(zari.DEFAULT_DB_DIR, False)
    if df.empty:
        sys.exit('No snapshots found in Documents/ZARI_Data - nothing to compare.')
    df = zari.deduplicate(zari.normalize_clean(df))
    df = zari.build_labels(df, 10, uninstalled=zari.load_uninstalled_labels())
    ts = pd.to_datetime(df['captured_at'], errors='coerce', format='mixed', utc=True)
    return df.assign(_ts=ts.fillna(ts.min())).sort_values('_ts', kind='stable').reset_index(drop=True)


# ── ZARI's preload rule ──────────────────────────────────────────────────────

def picks_single(p, classes, k):
    """Top k apps that are at least 10 % likely (PreloadPlanner.Plan without a verifier)."""
    order = np.argsort(-p, kind='stable')[:k]
    return [classes[i] for i in order if p[i] >= FLOOR]


def picks_pair(p_rf, p_nn, classes, k):
    """PreloadPlanner.Plan: the forest's picks; when the network's top app differs, it takes the last slot."""
    picks = picks_single(p_rf, classes, k)
    vi = int(np.argmax(p_nn))
    v_top = classes[vi]
    if v_top != classes[int(np.argmax(p_rf))] and k >= 2 and v_top not in picks and p_nn[vi] >= FLOOR:
        if len(picks) < k:
            picks.append(v_top)
        elif len(picks) >= 2:          # never replace the forest's own best pick
            picks[-1] = v_top
    return picks


def score(pick_fn, n_rows, y_true):
    """top_k[k-1] = share of rows whose real next app was among the apps ZARI would preload with k slots."""
    return [round(float(np.mean([y_true[i] in pick_fn(i, k) for i in range(n_rows)])), 4) for k in range(1, 6)]


# ── Fitting ──────────────────────────────────────────────────────────────────

def full_proba(model, X, classes):
    """predict_proba over every app, in `classes` order (an app the model never saw gets 0)."""
    out = np.zeros((len(X), len(classes)))
    col = {c: i for i, c in enumerate(classes)}
    p = model.predict_proba(X)
    for j, c in enumerate(model.classes_):
        out[:, col[c]] = p[:, j]
    return out


def fit_other(factory, X, y, w):
    model = factory()
    if 'sample_weight' in inspect.signature(model.fit).parameters:
        model.fit(X, y, sample_weight=w)
    else:
        model.fit(X, y)                # k-NN: cannot weight recent days
    return model


def fit_pair(X, y_idx, w, n):
    """The production pair: weighted forest, then the network distilled from it (zari.distil_network)."""
    rf = RandomForestClassifier(n_jobs=-1, **zari.RF_PARAMS)
    rf.fit(X, y_idx, sample_weight=w)
    nn = zari.distil_network(rf, X, n, w)
    return rf, nn


def pair_proba(rf, nn, X, n):
    p_rf = np.zeros((len(X), n))
    p_rf[:, rf.classes_] = rf.predict_proba(X)
    return p_rf, nn.predict(X[:, :12], verbose=0)


def evaluate_block(Xtr, ytr, Xte, yte, classes, wtr, timing=False):
    """Every model trained on (Xtr, ytr) and scored on (Xte, yte). Returns {name: metrics}."""
    n = len(classes)
    idx = {c: i for i, c in enumerate(classes)}
    out = {}

    t = time.perf_counter()
    rf, nn = fit_pair(Xtr, np.array([idx[c] for c in ytr]), wtr, n)
    pair_fit = time.perf_counter() - t
    p_rf, p_nn = pair_proba(rf, nn, Xte, n)
    out[SELECTED] = {'top_k': score(lambda i, k: picks_pair(p_rf[i], p_nn[i], classes, k), len(yte), yte)}
    out[RF_ALONE] = {'top_k': score(lambda i, k: picks_single(p_rf[i], classes, k), len(yte), yte)}
    out[NN_ALONE] = {'top_k': score(lambda i, k: picks_single(p_nn[i], classes, k), len(yte), yte)}
    if timing:
        out[SELECTED].update(fit_seconds=round(pair_fit, 2),
                             size_kb=round((len(pickle.dumps(rf)) + sum(a.nbytes for a in nn.get_weights())) / 1024))

    probs = {}
    for name, factory in OTHERS.items():
        t = time.perf_counter()
        model = fit_other(factory, Xtr, ytr, wtr)
        fit_s = time.perf_counter() - t
        p = probs[name] = full_proba(model, Xte, classes)
        out[name] = {'top_k': score(lambda i, k: picks_single(p[i], classes, k), len(yte), yte)}
        if timing:
            out[name].update(fit_seconds=round(fit_s, 2), size_kb=round(len(pickle.dumps(model)) / 1024))
    # LightGBM as the forest's second opinion, with the same rule the network uses (takes the last slot when it disagrees).
    p_lgb = probs['LightGBM']
    out[RF_LGBM] = {'top_k': score(lambda i, k: picks_pair(p_rf[i], p_lgb[i], classes, k), len(yte), yte)}
    # Soft voting: average the models' probabilities, then the normal preload rule.
    lr, et, xgb = probs['Logistic Regression'], probs['Extra Trees'], probs['XGBoost']
    for name, parts in {
        'Average: Random Forest + Logistic Regression': [p_rf, lr],
        'Average: Random Forest + network': [p_rf, p_nn],
        'Average: Random Forest + network + Logistic Regression': [p_rf, p_nn, lr],
        'Average: top 5 (RF, LR, Extra Trees, network, XGBoost)': [p_rf, lr, et, p_nn, xgb],
    }.items():
        p = sum(parts) / len(parts)
        out[name] = {'top_k': score(lambda i, k, p=p: picks_single(p[i], classes, k), len(yte), yte)}
    return out


def hour_baseline(train_df, test_df, classes):
    col = {c: i for i, c in enumerate(classes)}
    overall = np.zeros(len(classes))
    for app, c in train_df['label'].value_counts().items():
        overall[col[app]] = c
    by_hour = {}
    for h, grp in train_df.groupby(train_df['hour_of_day'].astype(int)):
        v = overall * 1e-6
        for app, c in grp['label'].value_counts().items():
            v[col[app]] += c
        by_hour[h] = v / v.sum()
    p = np.stack([by_hour.get(int(h), overall / overall.sum()) for h in test_df['hour_of_day']])
    yte = test_df['label'].to_numpy()
    return {'top_k': score(lambda i, k: picks_single(p[i], classes, k), len(yte), yte)}


def weighted_mean(blocks):
    """blocks: list of ({name: metrics}, rows). Row-weighted mean top_k per model."""
    total = sum(r for _, r in blocks)
    names = blocks[0][0].keys()
    return {n: {'top_k': [round(sum(b[n]['top_k'][k] * r for b, r in blocks) / total, 4) for k in range(5)]}
            for n in names}


def main():
    df = load_data()
    X = zari.build_features(df)
    y = df['label'].to_numpy()
    w_all = zari.recency_weights(df)
    classes = np.array(sorted(df['label'].unique()))
    slots = zari.preload_slots()
    k = slots - 1

    # 1. Hold-out: the newest 7 days, exactly like the real retraining.
    train_df, test_df, _ = zari.split_train_test(df)
    tr, te = train_df.index.to_numpy(), test_df.index.to_numpy()
    print(f'{len(df):,} rows, {len(classes)} apps, hold-out train {len(tr):,} / test {len(te):,} (newest 7 days), '
          f'preload count {slots}')
    holdout = evaluate_block(X[tr], y[tr], X[te], y[te], classes, zari.recency_weights(train_df), timing=True)
    holdout['Baseline: most used app at this hour'] = hour_baseline(train_df, test_df, classes)
    for name, m in sorted(holdout.items(), key=lambda kv: -kv[1]['top_k'][k]):
        print(f'  hold-out  {name:42s} {m["top_k"][k]:.1%}')

    # 2. Rolling check: 5 time splits.
    runs = []
    for tr_i, te_i in TimeSeriesSplit(n_splits=5).split(X):
        runs.append(evaluate_block(X[tr_i], y[tr_i], X[te_i], y[te_i], classes, zari.recency_weights(df.iloc[tr_i])))
    rolling = {}
    for name in runs[0]:
        a = np.array([r[name]['top_k'] for r in runs])
        rolling[name] = {'mean_top_k': [round(float(v), 4) for v in a.mean(axis=0)],
                         'std_top_k': [round(float(v), 4) for v in a.std(axis=0)]}
    for name, r in sorted(rolling.items(), key=lambda kv: -kv[1]['mean_top_k'][k]):
        print(f'  rolling   {name:42s} {r["mean_top_k"][k]:.1%} ± {r["std_top_k"][k]:.1%}')

    # 3. Real use: retrained once a week (like the engine), predicting the following week, over the newest 20 %.
    start = df['_ts'].iloc[int(round(len(df) * (1 - zari.TEST_FRACTION)))]
    blocks, unweighted = [], []
    week = start
    while week <= df['_ts'].iloc[-1]:
        trm = (df['_ts'] < week).to_numpy()
        tem = ((df['_ts'] >= week) & (df['_ts'] < week + pd.Timedelta(days=7))).to_numpy()
        if tem.sum() and trm.sum() >= 200:
            blocks.append((evaluate_block(X[trm], y[trm], X[tem], y[tem], classes,
                                          zari.recency_weights(df[trm])), int(tem.sum())))
            # The same pair with every day counting the same, to show what the weighting does.
            rf, nn = fit_pair(X[trm], np.array([np.searchsorted(classes, c) for c in y[trm]]),
                              np.ones(int(trm.sum())), len(classes))
            p_rf, p_nn = pair_proba(rf, nn, X[tem], len(classes))
            yt = y[tem]
            unweighted.append(({'pair': {'top_k': score(lambda i, kk: picks_pair(p_rf[i], p_nn[i], classes, kk),
                                                        len(yt), yt)}}, int(tem.sum())))
        week += pd.Timedelta(days=7)
    weekly = weighted_mean(blocks)
    weekly_unweighted = weighted_mean(unweighted)['pair']
    for name, m in sorted(weekly.items(), key=lambda kv: -kv[1]['top_k'][k]):
        print(f'  weekly    {name:42s} {m["top_k"][k]:.1%}')
    print(f'  weekly    {SELECTED + ", every day equal":42s} {weekly_unweighted["top_k"][k]:.1%}')

    rf_full = RandomForestClassifier(n_jobs=-1, **zari.RF_PARAMS).fit(X, y, sample_weight=w_all)
    importance = sorted(zip(FEATURES, rf_full.feature_importances_), key=lambda t: -t[1])
    out = {
        'generated_at': datetime.now().isoformat(timespec='seconds'),
        'data': {'rows': int(len(df)), 'apps': int(len(classes)),
                 'from': str(df['_ts'].min().date()), 'to': str(df['_ts'].max().date()),
                 'holdout_train_rows': int(len(tr)), 'holdout_test_rows': int(len(te)),
                 'weekly_blocks': len(blocks), 'weekly_rows': int(sum(r for _, r in blocks)),
                 'preload_slots': slots, 'recency_half_life_days': zari.RECENCY_HALF_LIFE_DAYS},
        'selected': SELECTED,
        'holdout': holdout, 'rolling': rolling, 'weekly': weekly,
        'weekly_selected_without_weighting': weekly_unweighted,
        'engine_fit': ENGINE_FIT, 'why_not_chosen': WHY_NOT,
        'rf_feature_importance': [(f, round(float(v), 4)) for f, v in importance],
    }
    res = HERE / 'results'
    res.mkdir(exist_ok=True)
    (res / 'results.json').write_text(json.dumps(out, indent=2), encoding='utf-8')
    (res / 'results.md').write_text(to_markdown(out), encoding='utf-8')
    (res / 'report.html').write_text(to_html(out), encoding='utf-8')
    print(f'Written to {res}')


# ── Report ───────────────────────────────────────────────────────────────────

def _p(v):
    return '--' if v is None else f'{v:.1%}'


def verdict(out):
    """Split the models by the primary test (weekly real use, the user's preload count)."""
    k = out['data']['preload_slots'] - 1
    sel = out['weekly'][SELECTED]['top_k'][k]
    ranked = sorted(((n, m['top_k'][k]) for n, m in out['weekly'].items() if n != SELECTED), key=lambda t: -t[1])
    above = [(n, v) for n, v in ranked if v >= sel]
    below = [(n, v) for n, v in ranked if v < sel]
    return sel, above, below


def to_markdown(out):
    d, k = out['data'], out['data']['preload_slots']
    sel, above, below = verdict(out)
    spread = out['rolling'][SELECTED]['std_top_k'][k - 1]
    L = [f"# Model comparison results ({out['generated_at']})", '',
         f"{d['rows']:,} snapshots, {d['apps']} apps, {d['from']} to {d['to']}. Score = the share of times the app you "
         f"opened next was among the apps ZARI would preload with your setting ({k}), using each model the way ZARI "
         f"would (apps at least 10 % likely, recent days weighted with a {d['recency_half_life_days']:g}-day half-life "
         f"where the model supports it).", '',
         f"## Selected: {SELECTED}", '',
         f"Real use (retrained weekly, {d['weekly_blocks']} weeks, {d['weekly_rows']:,} snapshots): **{_p(sel)}**. "
         f"Without recent-day weighting the same pair scores {_p(out['weekly_selected_without_weighting']['top_k'][k - 1])}.",
         '', '## Models that scored below the selected pair', '', '| Model | Real use | Gap |', '|---|---|---|']
    L += [f'| {n} | {_p(v)} | {(v - sel) * 100:+.1f} pts |' for n, v in below]
    L += ['', '## Models that scored at or above it, and why they were not chosen', '']
    if not above:
        L.append('None.')
    for n, v in above:
        noise = ' (inside the period-to-period swing of ±' + f'{spread * 100:.1f} pts)' if v - sel <= spread else ''
        L += [f"**{n}: {_p(v)}, {(v - sel) * 100:+.1f} pts{noise}.** {evidence(out, n)} "
              f"{out['why_not_chosen'].get(n, '')}", '']
    rk = ranks(out)
    L += ['', f'## All three tests (next app among your {k} preloads)', '',
          '| Model | Hold-out (newest 7 days) | Rolling (5 splits, mean ± swing) | Real use (weekly) | Average rank | Retrain time | Size | Runs in the C# engine |',
          '|---|---|---|---|---|---|---|---|']
    names = sorted(out['weekly'], key=lambda n: rk[n][1])
    for n in names:
        h, r = out['holdout'].get(n, {}), out['rolling'].get(n)
        L.append(f"| {n} | {_p(h.get('top_k', [None] * 5)[k - 1])} | "
                 f"{_p(r['mean_top_k'][k - 1])} ± {_p(r['std_top_k'][k - 1])} | {_p(out['weekly'][n]['top_k'][k - 1])} | "
                 f"{rk[n][1]:g} | {h.get('fit_seconds', '--')} s | {h.get('size_kb', '--')} KB | {out['engine_fit'].get(n, '--')} |")
    base = out['holdout'].get('Baseline: most used app at this hour')
    if base:
        L.append(f"| Baseline: most used app at this hour | {_p(base['top_k'][k - 1])} | | | | | | |")
    L += ['', '## What the Random Forest relies on (feature importance)', '']
    L += [f'- {f}: {v:.1%}' for f, v in out['rf_feature_importance']]
    return '\n'.join(L) + '\n'


def to_html(out):
    d, k = out['data'], out['data']['preload_slots']
    sel, above, below = verdict(out)
    spread = out['rolling'][SELECTED]['std_top_k'][k - 1]

    def bar(name, v, cls='', width=None):
        return (f'<div class="bar {cls}"><span class="name">{html.escape(name)}</span><span class="track">'
                f'<span class="fill" style="width:{(v if width is None else width) * 100:.1f}%"></span></span>'
                f'<span class="val">{_p(v)}</span></div>')

    bars = bar(SELECTED, sel, 'sel') + ''.join(bar(n, v, 'up') for n, v in above) + ''.join(bar(n, v) for n, v in below)
    whys = ''.join(
        f'<div class="why"><h3>{html.escape(n)} <span>{_p(v)} · {(v - sel) * 100:+.1f} pts'
        f'{" · inside the swing" if v - sel <= spread else ""}</span></h3>'
        f'<p>{html.escape(evidence(out, n))} {html.escape(out["why_not_chosen"].get(n, ""))}</p></div>'
        for n, v in above) or '<p>None.</p>'
    table = to_markdown(out).split('## All three tests')[1].split('## What the Random Forest')[0].strip().splitlines()
    head = ''.join(f'<th>{html.escape(c.strip())}</th>' for c in table[2].strip('|').split('|'))
    rows = ''.join('<tr>' + ''.join(f'<td>{html.escape(c.strip())}</td>' for c in ln.strip('|').split('|')) + '</tr>'
                   for ln in table[4:])
    top = out['rf_feature_importance'][0][1]
    imp = ''.join(bar(f, v, 'imp', width=v / top) for f, v in out['rf_feature_importance'])
    return f"""<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>ZARI model comparison</title><style>
body{{font:15px/1.55 system-ui,Segoe UI,sans-serif;max-width:1000px;margin:40px auto;padding:0 20px;color:#1b1d21}}
h1{{font-size:26px;margin-bottom:4px}} h2{{font-size:18px;margin-top:36px}} h3{{font-size:15px;margin:0 0 4px}}
h3 span{{font-weight:400;color:#5d636e}} .muted{{color:#5d636e}}
.bar{{display:grid;grid-template-columns:330px 1fr 70px;gap:12px;align-items:center;margin:6px 0}}
.track{{background:#eceef2;border-radius:6px;height:14px;overflow:hidden}} .fill{{display:block;height:100%;background:#9aa1ae}}
.sel .fill{{background:#1f7a4d}} .sel .name{{font-weight:600}} .up .fill{{background:#c07a1a}}
.imp .fill{{background:#1f7a4d}} .val{{font-variant-numeric:tabular-nums;text-align:right}}
.why{{border-left:3px solid #c07a1a;padding:4px 14px;margin:14px 0}} .why p{{margin:0}}
.key span{{display:inline-block;width:10px;height:10px;border-radius:2px;margin:0 6px 0 14px}}
table{{border-collapse:collapse;width:100%;font-size:13px;margin-top:8px}} th,td{{border-bottom:1px solid #e3e5ea;padding:6px 8px;text-align:left}}
th{{background:#f6f7f9}}</style></head><body>
<h1>ZARI model comparison</h1>
<p class="muted">{d['rows']:,} of your snapshots, {d['apps']} apps, {d['from']} to {d['to']}. Score = the share of times the app
you opened next was among the {k} apps ZARI would preload (your setting), with each model used the way ZARI would use it.
Generated {out['generated_at']}.</p>
<h2>Real use: retrained once a week, predicting the following week</h2>
<p class="key muted"><span style="background:#1f7a4d"></span>selected <span style="background:#c07a1a"></span>at or above it
<span style="background:#9aa1ae"></span>below it</p>{bars}
<p class="muted">Without recent-day weighting the selected pair scores {_p(out['weekly_selected_without_weighting']['top_k'][k - 1])}.
Scores move by about ±{spread * 100:.0f} points from one period to the next (rolling check), so smaller gaps are not proof.</p>
<h2>At or above the selected pair, and why they were not chosen</h2>{whys}
<h2>All three tests</h2><table><tr>{head}</tr>{rows}</table>
<h2>What the Random Forest relies on</h2>{imp}
</body></html>"""


def report_only():
    """Rebuild results.md and report.html from results/results.json without retraining anything."""
    res = HERE / 'results'
    out = json.loads((res / 'results.json').read_text(encoding='utf-8'))
    out['why_not_chosen'] = WHY_NOT
    (res / 'results.json').write_text(json.dumps(out, indent=2), encoding='utf-8')
    (res / 'results.md').write_text(to_markdown(out), encoding='utf-8')
    (res / 'report.html').write_text(to_html(out), encoding='utf-8')
    print(f'Report rebuilt in {res}')


if __name__ == '__main__':
    report_only() if '--report-only' in sys.argv else main()
