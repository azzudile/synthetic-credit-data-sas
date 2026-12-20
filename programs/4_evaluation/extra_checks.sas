/* Reset the SAS session before running this program.
   extra_checks.sas
   Checks that replace the figures computed outside SAS in Sections 4.5.5 and 4.5.6
   (blue text of the draft). Everything runs here, with PROC PYTHON (numpy, pandas).

   1. The copy in PrivBayes at the control (Section 4.5.5), file
      dm_diag_privbayes_eps10000_seed1.csv: synthetic records equal to a training
      record in all columns; share of synthetic amounts that occur among the training
      amounts; training records that occur more than once; test records equal to a
      training record.
   2. Order of the columns in MST (Section 4.5.6): columns identical value by value
      between test D (dm_diag_mst_nonumeric_seed1.csv) and the same data with property
      in the last column (dm_diag_mst_nonumeric_proplast_seed1.csv).
   3. Centre of MST (Section 4.5.6): total mutual information of each variable with all
      the others in three training files (full data, no numerical variables, all text),
      to see whether the centre found by MST (age, property, amount) is the variable
      with the largest total.
   4. Test D (Section 4.5.6): for each variable, dependence on property in the real and
      in the synthetic data; for each pair of the other 17 variables (136 pairs), mutual
      information conditional on property, with a permutation test (200 permutations
      within the levels of property, seed 1, dependence if p < 0.01).
   Numerical variables in the fixed bins of Section 3.7.1, the four ordinal ones as
   categories, as in evaluate_synthetic_data.sas.
   Output: &root/results/extra_checks.csv (one row per result) and the same rows in the log. */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let synpath = &root/synthetic/full;

proc python;
submit;
import itertools
import numpy as np
import pandas as pd

root = SAS.symget("root")
syn = SAS.symget("synpath")
CUTS = {"duration_months": [6, 12, 18, 24, 30, 36, 48, 60],
        "credit_amount": [500, 1000, 1500, 2000, 3000, 4000, 5000, 7500, 10000, 15000],
        "age_years": [25, 30, 35, 40, 45, 50, 55, 60, 70]}
out = []

def add(check, item, value, note=""):
    out.append(dict(check=check, item=item, value=value, note=note))
    print(check, "|", item, "|", value, "|", note)

def read(path):
    d = pd.read_csv(path)
    d.columns = [c.lower() for c in d.columns]
    return d

def binned(d):
    d = d.copy()
    for c, cuts in CUTS.items():
        if c in d.columns and pd.api.types.is_numeric_dtype(d[c]):
            d[c] = pd.cut(d[c].astype(float), [-np.inf] + cuts + [np.inf], right=True, labels=False)
    return d.astype(str)

def codes(s):
    return pd.factorize(s)[0]

def mi(x, y):
    # plug-in mutual information in nats, x and y integer codes
    n = len(x)
    t = np.zeros((x.max() + 1, y.max() + 1))
    np.add.at(t, (x, y), 1)
    p = t / n
    px = p.sum(1, keepdims=True); py = p.sum(0, keepdims=True)
    nz = p > 0
    return float((p[nz] * np.log(p[nz] / (px @ py)[nz])).sum())

def cmi(x, y, z):
    return sum((z == v).mean() * mi(x[z == v], y[z == v]) for v in np.unique(z))

# 1. the copy in PrivBayes at the control
tr = read(root + "/data/german_credit_train.csv")
te = read(root + "/data/german_credit_test.csv")
sy = read(syn + "/dm_diag_privbayes_eps10000_seed1.csv")
cols = list(tr.columns)
key = lambda d: d[cols].astype(str).agg("|".join, axis=1)
ktr, kte, ksy = key(tr), key(te), key(sy[cols])
add("1 copy", "synthetic records equal to a training record", int(ksy.isin(set(ktr)).sum()), "all " + str(len(cols)) + " columns")
add("1 copy", "share of synthetic amounts found among training amounts", round(float(sy["credit_amount"].isin(set(tr["credit_amount"])).mean()), 3))
add("1 copy", "training records occurring more than once", int(ktr.duplicated(keep=False).sum()))
add("1 copy", "test records equal to a training record", int(kte.isin(set(ktr)).sum()))
for _, r in sy[ksy.isin(set(ktr))].iterrows():
    add("1 copy", "amount of the copied record", int(r["credit_amount"]))

# 2. order of the columns
d = read(syn + "/dm_diag_mst_nonumeric_seed1.csv")
f = read(syn + "/dm_diag_mst_nonumeric_proplast_seed1.csv")
common = [c for c in d.columns if c in f.columns]
same = [c for c in common if len(d) == len(f) and (d[c].astype(str).values == f[c].astype(str).values).all()]
add("2 column order", "columns compared", len(common))
add("2 column order", "columns identical value by value", len(same), " ".join(same))

# 3. total mutual information of each variable
for label, fname in [("full data", "german_credit_train.csv"),
                     ("no numerical variables", "german_credit_train_nonumeric.csv"),
                     ("all text", "german_credit_train_alltext.csv")]:
    x = binned(read(root + "/data/" + fname))
    c = {v: codes(x[v]) for v in x.columns}
    tot = {v: sum(mi(c[v], c[w]) for w in x.columns if w != v) for v in x.columns}
    rank = sorted(tot, key=lambda v: -tot[v])
    for i, v in enumerate(rank[:3]):
        add("3 total MI", label + ", rank " + str(i + 1), v, str(round(tot[v], 4)))

# 4. test D: dependence on property and conditional independence
rng = np.random.default_rng(1)
B = 200
real = binned(read(root + "/data/german_credit_train_nonumeric.csv"))
synd = binned(read(syn + "/dm_diag_mst_nonumeric_seed1.csv"))
others = [v for v in real.columns if v != "property"]

def perm_p(x, y, z, stat):
    obs = stat(x, y, z)
    cnt = 0
    for _ in range(B):
        yp = y.copy()
        if z is None:
            yp = rng.permutation(yp)
        else:
            for v in np.unique(z):
                idx = np.where(z == v)[0]
                yp[idx] = rng.permutation(yp[idx])
        if stat(x, yp, z) >= obs:
            cnt += 1
    return obs, (cnt + 1) / (B + 1)

for name, data in [("real", real), ("synthetic", synd)]:
    c = {v: codes(data[v]) for v in data.columns}
    z = c["property"]
    kept = []
    for v in others:
        obs, p = perm_p(c[v], z, None, lambda a, b, _: mi(a, b))
        if p < 0.01:
            kept.append(v)
    add("4 test D", name + ": variables dependent on property", len(kept), " ".join(kept))
    n_dep = 0
    for a, b in itertools.combinations(others, 2):
        obs, p = perm_p(c[a], c[b], z, cmi)
        if p < 0.01:
            n_dep += 1
    add("4 test D", name + ": pairs dependent given property", n_dep, "of " + str(len(others) * (len(others) - 1) // 2))

pd.DataFrame(out).to_csv(root + "/results/extra_checks.csv", index=False)
print(pd.DataFrame(out).to_string())
endsubmit;
run;
