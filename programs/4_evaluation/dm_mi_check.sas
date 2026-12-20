/* dm_mi_check.sas
   Which data does SAS Data Maker evaluate? (Section 4.5.6)
   The mutual information heat maps of Data Maker give, for property and housing,
   0.2154 in the real training data and 0.0014, 0.0029 and 0.0083 in the synthetic
   data of MST at epsilon 10,000 with seeds 1, 2 and 3. The value 0.2154 is the
   mutual information divided by the geometric mean of the two entropies. This
   program computes the same measure on the training file and on the synthetic files
   exported from Data Maker. If the values of the exported files differ from those of
   the heat maps, Data Maker computes its metrics on a sample of its own and not on
   the file that the user downloads.
   Output: results/dm_mi_check.csv (and the log). Less than a minute.              */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let synpath = &root/synthetic/full;

proc python;
submit;
import os
import numpy as np
import pandas as pd

root = SAS.symget("root"); syn = SAS.symget("synpath")

def entropy(p):
    p = p[p > 0]
    return float(-(p * np.log(p)).sum())

def nmi_geometric(a, b):
    t = pd.crosstab(a.astype(str), b.astype(str)).to_numpy(float)
    p = t / t.sum()
    pa, pb = p.sum(1), p.sum(0)
    mi = entropy(pa) + entropy(pb) - entropy(p.ravel())
    return mi / np.sqrt(entropy(pa) * entropy(pb))

rows = []
files = [("real training data", root + "/data/german_credit_train.csv")] + [
    (f, syn + "/" + f) for f in ["dm_diag_mst_eps10000_seed1.csv", "dm_diag_mst_eps10000_seed2.csv",
                                 "dm_diag_mst_eps10000_seed3.csv", "dm_diag_privbayes_eps10000_seed1.csv"]]
for label, path in files:
    if not os.path.exists(path):
        print("SKIPPED, not found:", path); continue
    d = pd.read_csv(path); d.columns = [c.lower() for c in d.columns]
    rows.append(dict(file=label, records=len(d),
                     nmi_property_housing=round(nmi_geometric(d["property"], d["housing"]), 4)))
    print(rows[-1])
pd.DataFrame(rows).to_csv(root + "/results/dm_mi_check.csv", index=False)
endsubmit;
run;
