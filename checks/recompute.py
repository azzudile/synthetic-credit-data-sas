"""Independent recomputation, in Python, of the measures that
evaluate_synthetic_data.sas writes to results_by_run.csv.
Random forest, DCR and membership inference are not recomputed: they depend on
CAS forest randomness and on the SAS SURVEYSELECT sample of members."""
import sys, numpy as np, pandas as pd
import os
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
interval = ['duration_months', 'credit_amount', 'age_years']
ordinal = ['installment_rate_pct', 'residence_since', 'existing_credits', 'num_dependents']
numvars = interval + ordinal
nominal = ['checking_account', 'credit_history', 'purpose', 'savings_account', 'employment_since',
           'personal_status_sex', 'other_debtors', 'property', 'other_installment_plans', 'housing',
           'job', 'telephone', 'foreign_worker']

def cut(x, edges, labels):
    # SAS ranges low-a, a<-b, ..., c<-high : right-closed intervals
    out = np.full(len(x), '.', dtype=object)
    v = np.asarray(x, dtype=float)
    ok = ~np.isnan(v)
    idx = np.searchsorted(edges, v[ok], side='left')  # value == edge goes to lower bin
    out[ok] = np.array(labels, dtype=object)[idx]
    return out
DUR = ([6, 12, 18, 24, 30, 36, 48, 60], list('abcdefghi'))
AMT = ([500, 1000, 1500, 2000, 3000, 4000, 5000, 7500, 10000, 15000], list('abcdefghijk'))
AGE = ([25, 30, 35, 40, 45, 50, 55, 60, 70], list('abcdefghij'))

def best12(v):
    if pd.isna(v): return '.'
    v = float(v)
    if v == int(v): return str(int(v))
    return ('%.10g' % v)

def load(path):
    d = pd.read_csv(path)
    for c in numvars:
        d[c] = pd.to_numeric(d[c], errors='coerce')
    for c in nominal + ['credit_risk']:
        d[c] = d[c].fillna('').astype(str).str.strip()
    return d

def colvals(d, c):
    if c == 'duration_months': return cut(d[c], *DUR)
    if c == 'credit_amount': return cut(d[c], *AMT)
    if c == 'age_years': return cut(d[c], *AGE)
    if c in ordinal: return np.array([best12(v) for v in d[c]], dtype=object)
    return d[c].values

def tvd_jsd(ref, syn):
    t, j = [], []
    for c in numvars + nominal:
        pr = pd.Series(colvals(ref, c)).value_counts(normalize=True)
        ps = pd.Series(colvals(syn, c)).value_counts(normalize=True)
        a = pd.concat([pr, ps], axis=1).fillna(0).values
        r, s = a[:, 0], a[:, 1]
        t.append(0.5 * np.abs(r - s).sum())
        m = (r + s) / 2
        jj = 0.5 * np.sum(np.where(r > 0, r * np.log2(np.where(r > 0, r, 1) / m), 0)) \
           + 0.5 * np.sum(np.where(s > 0, s * np.log2(np.where(s > 0, s, 1) / m), 0))
        j.append(jj)
    return np.mean(t), np.mean(j)

def spearman_diff(ref, syn):
    A = ref[numvars].rank().corr(); B = syn[numvars].rank().corr()
    vals = []
    for i in range(len(numvars)):
        for k in range(i + 1, len(numvars)):
            a, b = A.iat[i, k], B.iat[i, k]
            if not (np.isnan(a) or np.isnan(b)): vals.append(abs(a - b))
    return np.mean(vals) if vals else np.nan

def cramer(a, b):
    O = pd.crosstab(a, b).values.astype(float); n = len(a)
    r, k = O.shape
    if r < 2 or k < 2: return np.nan
    E = O.sum(1, keepdims=True) * O.sum(0, keepdims=True) / n
    phi2 = ((O - E) ** 2 / E).sum() / n
    phi2c = max(0, phi2 - (r - 1) * (k - 1) / (n - 1))
    rc = r - (r - 1) ** 2 / (n - 1); kc = k - (k - 1) ** 2 / (n - 1)
    if min(rc, kc) <= 1: return np.nan
    return np.sqrt(phi2c / (min(rc, kc) - 1))

def cv_diff(ref, syn):
    vals = []
    for i in range(len(nominal)):
        for k in range(i + 1, len(nominal)):
            a = cramer(ref[nominal[i]], ref[nominal[k]]); b = cramer(syn[nominal[i]], syn[nominal[k]])
            if not (np.isnan(a) or np.isnan(b)): vals.append(abs(a - b))
    return np.mean(vals) if vals else np.nan

def design(df, levels):
    cols = [np.ones(len(df))] + [df[c].values.astype(float) for c in numvars]
    for c in nominal:
        for l in levels[c][:-1]:          # reference = last level (sorted), as PARAM=REF
            cols.append((df[c].values == l).astype(float))
    return np.column_stack(cols)

def fit_lr(trn, maxiter=25):
    d = trn[(trn[nominal] != '').all(axis=1) & trn[numvars].notna().all(axis=1)]
    d = d[d.credit_risk.isin(['bad', 'good'])]
    levels = {c: sorted(d[c].unique()) for c in nominal}
    X = design(d, levels); y = (d.credit_risk == 'bad').values.astype(float)
    p0 = y.mean(); b = np.zeros(X.shape[1]); b[0] = np.log(p0 / (1 - p0))
    def ll(b):
        eta = X @ b; return np.sum(y * eta - np.logaddexp(0, eta))
    cur = ll(b)
    for _ in range(maxiter):
        p = 1 / (1 + np.exp(-(X @ b)))
        W = p * (1 - p); g = X.T @ (y - p); H = X.T @ (X * W[:, None])
        try: step = np.linalg.solve(H, g)
        except np.linalg.LinAlgError: step = np.linalg.lstsq(H, g, rcond=None)[0]
        t = 1.0
        while t > 1e-6:
            nb = b + t * step; nl = ll(nb)
            if nl >= cur - 1e-12: break
            t /= 2
        rel = abs(nl - cur) / (abs(cur) + 1e-6)
        b, cur = nb, nl
        if np.max(np.abs(g)) < 1e-8 or rel < 1e-10: break
    return b, levels

def auc(score, ybad):
    s1 = score[ybad]; s0 = score[~ybad]
    D = s1[:, None] - s0[None, :]
    return ((D > 0) + 0.5 * (D == 0)).mean()

def lr_auc(trn, test):
    b, levels = fit_lr(trn)
    ok = np.ones(len(test), bool)
    for c in nominal: ok &= test[c].isin(levels[c]).values
    X = design(test[ok], levels)
    p = X @ b
    return auc(p, (test[ok].credit_risk == 'bad').values), int((~ok).sum())

def exact_share(syn, ref):
    cols = numvars + nominal
    key = lambda d: set(map(tuple, d[cols].astype(str).values))
    rk = key(ref)
    return np.mean([tuple(r) in rk for r in syn[cols].astype(str).values])

if __name__ == '__main__':
    train = load(R + '/data/german_credit_train.csv'); test = load(R + '/data/german_credit_test.csv')
    train_bad = train[train.credit_risk == 'bad']
    res = pd.read_csv(R + '/results/results_by_run.csv')
    rows = []
    for _, r in res.iterrows():
        f = r['file']
        if f == 'REAL' or r['method'] == 'real_data':
            syn = train.copy(); mode = 'full'
        else:
            syn = load(R + '/synthetic/full/' + f)
            mode = 'augment' if r['method'] in ('smote', 'dm_smote') else 'full'
        ref = train_bad if mode == 'augment' else train
        trn = pd.concat([train, syn]) if mode == 'augment' else syn
        t, j = tvd_jsd(ref, syn)
        try: a, miss = lr_auc(trn, test)
        except Exception as e: a, miss = np.nan, np.nan
        rows.append(dict(file=f, n=len(syn), bad_share=(syn.credit_risk == 'bad').mean(), TVD=t, JSD=j,
                         spearman_diff=spearman_diff(ref, syn), cramersV_diff=cv_diff(ref, syn),
                         AUC_logreg=a, lr_unscored=miss, exact=exact_share(syn, ref)))
    py = pd.DataFrame(rows)
    py.to_csv(R + '/checks/python_results.csv', index=False)
    m = res.merge(py, on='file', suffixes=('_sas', '_py'))
    out = []
    for c, cp in [('n_records', 'n'), ('bad_share_sas', 'bad_share_py'), ('TVD_sas', 'TVD_py'), ('JSD_sas', 'JSD_py'),
                  ('spearman_diff_sas', 'spearman_diff_py'), ('cramersV_diff_sas', 'cramersV_diff_py'),
                  ('AUC_logreg_sas', 'AUC_logreg_py'), ('lr_unscored_test', 'lr_unscored'), ('exact_copies', 'exact')]:
        d = (m[c] - m[cp]).abs()
        out.append((c, d.max(), m.loc[d.idxmax(), 'file'] if d.notna().any() else ''))
    for o in out: print('%-22s max abs diff %.5f  (%s)' % o)
    m.to_csv(R + '/checks/compare.csv', index=False)
