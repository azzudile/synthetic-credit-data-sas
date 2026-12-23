/* Reset the SAS session before running this program.
   dpmm_aim.sas
   AIM of the open-source library dpmm (Mahiou et al., 2025), which SAS Data Maker
   does not offer, trained on german_credit_train.csv in the same way as the MST of
   dpmm in dpmm_step1.sas: default discretiser, delta = 1e-5, the bounds of the three
   numerical variables taken from the training data, 700 records generated.
   Runs: epsilon 1, 10 and 10,000 (control), seeds 1, 2 and 3: nine files.
   Run it only after dpmm_step0.sas has printed DPMM IMPORT OK.

   Files already written are skipped, so if the session stops the program can be
   started again and goes on from where it stopped.

   Compatibility: with some releases of scipy the identity matrices of dpmm (an
   older class of linear operator) make AIM fail inside scipy. If the first fit
   fails for this reason, the program replaces them with ordinary sparse identity
   matrices from scipy, which are the same matrices, and fits again. The column
   "shim" of the output says whether this was needed.

   New files in synthetic/full: dpmm_aim_eps<e>_seed<s>.csv
   Progress: results/dpmm_aim_progress.txt (one line per step)
   Output: results/dpmm_aim.csv, rewritten after each file, with the seconds per run,
   the share of defaulters, the median amount, the Cramer's V (correction of
   Bergsma, 2013) of property and housing and of the current account and default,
   and the mean over the ten pairs most associated in the real data, computed as in
   evaluate_synthetic_data.sas. The full measures (TSTR AUC, privacy, bank
   measures) come from evaluate_synthetic_data.sas and evaluate_bank_measures.sas,
   which now also evaluate these files. */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let outpath = &root/synthetic/full;

proc python;
submit;
import sys, time, os, itertools, warnings
root = SAS.symget("root")
prog = root + "/results/dpmm_aim_progress.txt"
def step(msg):
    with open(prog, "a") as f:
        f.write(time.strftime("%H:%M:%S") + " pid " + str(os.getpid()) + " " + msg + "\n")
step("python started")
sys.path.insert(0, SAS.symget("pylib"))
warnings.filterwarnings("ignore")
import numpy as np
import pandas as pd
import scipy
from dpmm.pipelines import AIMPipeline
step("imports done, scipy " + scipy.__version__)

shim = {"on": False}
def apply_shim():
    import dpmm.models.aim as aim_module
    from scipy import sparse
    aim_module.Identity = lambda n, dtype=float: sparse.identity(n, dtype=float, format="csr")
    shim["on"] = True
    step("shim applied: sparse identity matrices")

outdir = SAS.symget("outpath")
CUTS = {"duration_months": [6, 12, 18, 24, 30, 36, 48, 60],
        "credit_amount": [500, 1000, 1500, 2000, 3000, 4000, 5000, 7500, 10000, 15000],
        "age_years": [25, 30, 35, 40, 45, 50, 55, 60, 70]}

def prep(d):
    d = d.copy(); d.columns = [c.lower() for c in d.columns]
    for c, cuts in CUTS.items():
        if c in d.columns:
            d[c] = pd.cut(d[c].astype(float), [-np.inf] + cuts + [np.inf], right=True, labels=False)
    return d.astype(str)

def vbc(a, b):
    t = pd.crosstab(a, b).to_numpy(float); n = t.sum(); r, k = t.shape
    if r < 2 or k < 2:
        return 0.0
    e = t.sum(1, keepdims=True) * t.sum(0, keepdims=True) / n
    phi2 = ((t - e) ** 2 / e).sum() / n
    phi2c = max(0.0, phi2 - (k - 1) * (r - 1) / (n - 1))
    rc = r - (r - 1) ** 2 / (n - 1); kc = k - (k - 1) ** 2 / (n - 1)
    den = min(kc - 1, rc - 1)
    return float(np.sqrt(phi2c / den)) if den > 0 else 0.0

df = pd.read_csv(root + "/data/german_credit_train.csv")
R = prep(df)
pairs = list(itertools.combinations(R.columns, 2))
vr = {p: vbc(R[p[0]], R[p[1]]) for p in pairs}
top = sorted(pairs, key=lambda p: -vr[p])[:10]
def vpair(M, a, b):
    return vbc(M[a], M[b])

def measures(path, label):
    raw = pd.read_csv(path); raw.columns = [c.lower() for c in raw.columns]
    S = prep(raw)
    return dict(file=label, bad_share=round(float((raw["credit_risk"] == "bad").mean()), 3),
                median_amount=float(raw["credit_amount"].median()),
                v_property_housing=round(vpair(S, "property", "housing"), 3),
                v_checking_default=round(vpair(S, "checking_account", "credit_risk"), 3),
                mean_v_top10=round(float(np.mean([vbc(S[a], S[b]) for a, b in top])), 3))

rows = [dict(file="real", bad_share=round(float((df["credit_risk"] == "bad").mean()), 3),
             median_amount=float(df["credit_amount"].median()),
             v_property_housing=round(vpair(R, "property", "housing"), 3),
             v_checking_default=round(vpair(R, "checking_account", "credit_risk"), 3),
             mean_v_top10=round(float(np.mean([vr[p] for p in top])), 3))]
step("real data done")

cat_cols = [c for c in df.columns if not pd.api.types.is_numeric_dtype(df[c])]
num_cols = [c for c in df.columns if c not in cat_cols]
dfc = df.copy()
for c in cat_cols:
    dfc[c] = dfc[c].astype("category")
domain = {c: {"lower": int(df[c].min()), "upper": int(df[c].max())} for c in num_cols}

def fit_generate(eps, seed):
    pipe = AIMPipeline(epsilon=eps, delta=1e-5)
    pipe.fit(dfc.copy(), domain=domain, random_state=seed)
    return pipe.generate(n_records=len(df), random_state=seed)

out_csv = root + "/results/dpmm_aim.csv"
for eps in (1, 10, 10000):
    for seed in (1, 2, 3):
        name = "dpmm_aim_eps" + str(eps) + "_seed" + str(seed) + ".csv"
        path = outdir + "/" + name
        if os.path.exists(path):
            step("exists, measured again: " + name)
            r = measures(path, name); r["seconds"] = None; r["shim"] = None
            rows.append(r); pd.DataFrame(rows).to_csv(out_csv, index=False)
            continue
        step("start " + name)
        t0 = time.time()
        try:
            syn = fit_generate(eps, seed)
        except Exception as err:
            if shim["on"]:
                raise
            step("first fit failed (" + type(err).__name__ + ": " + str(err)[:150] + "), retry with shim")
            apply_shim()
            t0 = time.time()
            syn = fit_generate(eps, seed)
        syn.to_csv(path, index=False)
        r = measures(path, name)
        r["seconds"] = round(time.time() - t0); r["shim"] = shim["on"]
        rows.append(r); print(r)
        pd.DataFrame(rows).to_csv(out_csv, index=False)
        step("done " + name + " (" + str(r["seconds"]) + " s)")

print(pd.DataFrame(rows).to_string())
step("finished")
endsubmit;
run;
