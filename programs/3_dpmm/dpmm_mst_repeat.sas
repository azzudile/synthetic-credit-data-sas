/* Reset the SAS session before running this program.
   dpmm_mst_repeat.sas
   Run-to-run variation of the MST of dpmm (Section 4.5.6). The four configurations
   of dpmm_step1.sas (epsilon 1 and 10,000; default discretiser and 100 bins of equal
   width) are trained twice more with the same seed, 1, and compared with the files
   already evaluated (rep1). Run it only after dpmm_step0.sas has printed DPMM IMPORT OK.
   About 2 to 3 minutes per configuration, so 15 to 25 minutes in all.
   New files in synthetic/full: dpmm_mst_eps<e>_<binning>_seed1_rep2.csv and _rep3.csv
   For rep1, rep2 and rep3 the program reports the median amount, the Cramer's V
   (correction of Bergsma, 2013) of property and housing and of the current account and
   default, and the mean over the ten pairs most associated in the real data, computed
   as in evaluate_synthetic_data.sas (fixed bins of Section 3.7.1, ordinal variables
   as categories).
   Progress: results/dpmm_mst_repeat_progress.txt
   Output: results/dpmm_mst_repeat.csv, rewritten after each file. */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let outpath = &root/synthetic/full;

proc python;
submit;
import sys, time, os, itertools, warnings
root = SAS.symget("root")
prog = root + "/results/dpmm_mst_repeat_progress.txt"
def step(msg):
    with open(prog, "a") as f:
        f.write(time.strftime("%H:%M:%S") + " pid " + str(os.getpid()) + " " + msg + "\n")
step("python started")
sys.path.insert(0, SAS.symget("pylib"))
warnings.filterwarnings("ignore")
import numpy as np
import pandas as pd
from dpmm.pipelines import MSTPipeline
step("imports done")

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

def measures(path, label):
    raw = pd.read_csv(path); raw.columns = [c.lower() for c in raw.columns]
    S = prep(raw)
    return dict(file=label, median_amount=float(raw["credit_amount"].median()),
                v_property_housing=round(vbc(S["property"], S["housing"]), 3),
                v_checking_default=round(vbc(S["checking_account"], S["credit_risk"]), 3),
                mean_v_top10=round(float(np.mean([vbc(S[a], S[b]) for a, b in top])), 3))

rows = [dict(file="real", median_amount=float(df["credit_amount"].median()),
             v_property_housing=round(vr[("property", "housing")] if ("property", "housing") in vr else vr[("housing", "property")], 3),
             v_checking_default=round(vr[("checking_account", "credit_risk")] if ("checking_account", "credit_risk") in vr else vr[("credit_risk", "checking_account")], 3),
             mean_v_top10=round(float(np.mean([vr[p] for p in top])), 3))]
step("real data done")

cat_cols = [c for c in df.columns if not pd.api.types.is_numeric_dtype(df[c])]
num_cols = [c for c in df.columns if c not in cat_cols]
dfc = df.copy()
for c in cat_cols:
    dfc[c] = dfc[c].astype("category")
domain = {c: {"lower": int(df[c].min()), "upper": int(df[c].max())} for c in num_cols}

seed = 1
for eps, binning in [(10000, "default"), (10000, "uniform100"), (1, "default"), (1, "uniform100")]:
    base = "dpmm_mst_eps" + str(eps) + "_" + binning + "_seed" + str(seed)
    if os.path.exists(outdir + "/" + base + ".csv"):
        r = measures(outdir + "/" + base + ".csv", base + " rep1")
        rows.append(r); print(r)
    for rep in (2, 3):
        step("start " + base + " rep" + str(rep))
        t0 = time.time()
        kw = dict(epsilon=eps, delta=1e-5)
        if binning == "uniform100":
            kw.update(binner_type="uniform", proc_epsilon=None, n_bins=100)
        pipe = MSTPipeline(**kw)
        pipe.fit(dfc.copy(), domain=domain, random_state=seed)
        syn = pipe.generate(n_records=len(df), random_state=seed)
        name = base + "_rep" + str(rep) + ".csv"
        syn.to_csv(outdir + "/" + name, index=False)
        r = measures(outdir + "/" + name, base + " rep" + str(rep))
        r["seconds"] = round(time.time() - t0)
        rows.append(r); print(r)
        pd.DataFrame(rows).to_csv(root + "/results/dpmm_mst_repeat.csv", index=False)
        step("done " + name + " (" + str(r["seconds"]) + " s)")

pd.DataFrame(rows).to_csv(root + "/results/dpmm_mst_repeat.csv", index=False)
print(pd.DataFrame(rows).to_string())
step("finished")
endsubmit;
run;
