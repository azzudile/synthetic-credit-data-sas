/* Reset the SAS session before running this program.
   smote_reconstruction_dm.sas
   The reconstruction attack of Ganev et al. (2026), as in smote_reconstruction.sas,
   on SMOTE files of SAS Data Maker generated with more synthetic records per real
   defaulter (Section 4.3.4). The model is the SMOTE version trained on the 210 real
   defaulters with seed 1; only the generation step changes:
     dm_smote_x5_seed1.csv    output row multiplier 5  (1,050 records)
     dm_smote_x20_seed1.csv   output row multiplier 20 (4,200 records)
   the same ratios as the unrounded SAS files of group A (5 and 20 per real defaulter).
   Files that do not exist are skipped. Besides the attack, the program counts the
   synthetic records that are exact copies of a real defaulter (all 21 columns) and the
   distinct real defaulters copied.
   Output: &root/results/smote_reconstruction_dm.csv */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let synpath = &root/synthetic/full;

proc python;
submit;
import os
import numpy as np
import pandas as pd

root = SAS.symget("root")
synpath = SAS.symget("synpath")
cols = ["duration_months", "credit_amount", "age_years", "installment_rate_pct",
        "residence_since", "existing_credits", "num_dependents"]

def _kneighbors(X, x, n):
    d = np.sqrt(((X - x) ** 2).sum(axis=1))
    return np.argsort(d, kind="stable")[:n]

def check_collinear(a, b, c, line_eps=1e-12):
    ab = b - a; ac = c - a
    nab = np.linalg.norm(ab); nac = np.linalg.norm(ac)
    if nab == 0 or nac == 0:
        return False
    cos_theta = np.dot(ab, ac) / (nab * nac)
    return np.abs(np.abs(cos_theta) - 1) < line_eps

def find_intersection_point(points_i, points_j, line_eps=1e-12):
    p1 = np.mean(points_i, axis=0); v1 = points_i[0] - p1
    p2 = np.mean(points_j, axis=0); v2 = points_j[0] - p2
    A = np.column_stack((v1, -v2)); b = p2 - p1
    try:
        a_, b_ = np.linalg.lstsq(A, b, rcond=None)[0]
        pi = p1 + a_ * v1; pj = p2 + b_ * v2
        if np.allclose(pi, pj, atol=line_eps):
            return True, pi
        return False, None
    except np.linalg.LinAlgError:
        return False, None

def find_line(i, nbs, X, line_eps=1e-12):
    for idx_j, j in enumerate(nbs):
        for k in nbs[idx_j + 1:]:
            a, b, c = X[i], X[j], X[k]
            if check_collinear(a, b, c, line_eps):
                return j, k, a, b, c
    return None

def smote_reconstruction_attack(X_minority, k=5, r=5, nbs_multiple=2, inter_multiple=3, line_eps=1e-12):
    N, d = X_minority.shape
    lines, mids = [], []
    k_nbs = min(int(nbs_multiple * k * r + 1), N)
    visited = set()
    for i in range(N):
        if i in visited:
            continue
        visited.add(i)
        nbs = _kneighbors(X_minority, X_minority[i], k_nbs)[1:]
        nbs = [j for j in nbs if j not in visited]
        res = find_line(i, nbs, X_minority, line_eps)
        if res:
            j, kk, a, b, _ = res
            lines.append(set([i, j, kk])); visited.update([j, kk])
            for l in nbs:
                if l in [i, j, kk]:
                    continue
                if check_collinear(a, b, X_minority[l], line_eps):
                    lines[-1].add(l); visited.add(l)
            mids.append(np.mean(X_minority[list(lines[-1])], axis=0))
    mids = np.array(mids)
    if len(mids) == 0:
        return np.empty((0, d)), 0
    rec, inter = [], []
    k_m = min(int(nbs_multiple * k + 1), len(mids))
    seen = set()
    for i, m in enumerate(mids):
        for j in _kneighbors(mids, m, k_m)[1:]:
            t = (min(i, j), max(i, j))
            if t in seen:
                continue
            seen.add(t)
            ok, p = find_intersection_point(X_minority[list(lines[i])], X_minority[list(lines[j])], line_eps)
            if ok:
                for idx, q in enumerate(rec):
                    if np.allclose(p, q, atol=line_eps):
                        inter[idx].add(t); break
                else:
                    rec.append(p); inter.append(set([t]))
    keep = [i for i, s in enumerate(inter) if len(s) >= inter_multiple]
    rec = np.array([rec[i] for i in keep]) if keep else np.empty((0, d))
    return rec, len(lines)

def calculate_scores(X_real_minority, predictions, atol):
    if len(predictions) == 0:
        return 0, 0.0, 0.0
    Xu = np.unique(X_real_minority, axis=0)
    dup = np.all(np.isclose(predictions[:, None], predictions[None, :], atol=atol), axis=2)
    np.fill_diagonal(dup, False)
    pu = predictions[~np.any(np.triu(dup), axis=1)]
    matches = np.all(np.isclose(pu[:, None, :], Xu[None, :, :], atol=atol), axis=2)
    tp = int(np.sum(np.any(matches, axis=1)))
    return tp, tp / len(predictions), tp / len(Xu)


train = pd.read_csv(root + "/data/german_credit_train.csv")
train.columns = [c.lower() for c in train.columns]
real = train[train["credit_risk"].astype(str).str.strip() == "bad"].reset_index(drop=True)
allcols = list(real.columns)
rkey = real[allcols].astype(str).agg("|".join, axis=1)
rows = []
for name in ["dm_smote_seed1", "dm_smote_x5_seed1", "dm_smote_x20_seed1"]:
    path = synpath + "/" + name + ".csv"
    if not os.path.exists(path):
        print("SKIPPED, not found:", path)
        continue
    syn = pd.read_csv(path)
    syn.columns = [c.lower() for c in syn.columns]
    S = syn[cols].to_numpy(float)
    R = real[cols].to_numpy(float)
    ratio = len(S) / len(R)
    skey = syn[allcols].astype(str).agg("|".join, axis=1)
    row = dict(file=name, real_defaulters=len(R), synthetic=len(S), ratio=round(ratio, 2),
               whole_numbers=bool(np.all(S == np.round(S))),
               exact_copies=int(skey.isin(set(rkey)).sum()),
               real_defaulters_copied=int(rkey.isin(set(skey)).sum()))
    rec, nlines = smote_reconstruction_attack(S, k=5, r=ratio, line_eps=1e-12)
    tp, prec, recl = calculate_scores(R, rec, atol=1e-6)
    row.update(lines_raw=nlines, reconstructed_raw=len(rec), true_pos_raw=tp,
               precision_raw=round(prec, 4), recall_raw=round(recl, 4))
    mu, sd = S.mean(axis=0), S.std(axis=0)
    sd[sd == 0] = 1.0
    rec, nlines = smote_reconstruction_attack((S - mu) / sd, k=5, r=ratio, line_eps=1e-9)
    tp, prec, recl = calculate_scores((R - mu) / sd, rec, atol=1e-6)
    row.update(lines_std=nlines, reconstructed_std=len(rec), true_pos_std=tp,
               precision_std=round(prec, 4), recall_std=round(recl, 4))
    rows.append(row)
    print(row)

pd.DataFrame(rows).to_csv(root + "/results/smote_reconstruction_dm.csv", index=False)
print(pd.DataFrame(rows).to_string())
endsubmit;
run;
