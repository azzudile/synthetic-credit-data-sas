/* Reset the SAS session before running this program.
   dpmm, PrivBayes: the PrivBayes pipeline of dpmm (sassoftware/dpmm, Mahiou et al.,
   2025) on the German Credit training data, with the values of epsilon and of the
   degree used by Budnyuk (2025) on the wine data: epsilon 0.1, 5 and 100, degree
   1, 2 and 3, seed 1, and degree 4. In dpmm the degree is the size of the largest
   clique of the network (models/priv_bayes.py), so each variable has degree - 1
   parents: degree 1 gives independent columns, and degree 4 corresponds to the
   default of 3 parents in Data Maker.
   Set DEGREES below to run only some of them (first run: 1 2 3; second run: 4).
   Run it only after dpmm_step0.sas has printed DPMM IMPORT OK (same library and
   patch as dpmm_step1.sas).

   Settings: those of the PrivBayes example of the dpmm repository
   (examples/example_privbayes.ipynb), which Budnyuk (2025) refers to:
   PrivTree bins with a preprocessing budget of 0.1, number of bins auto,
   5,000 iterations, compressed domains, maximum model size 80 MB, delta 1e-5.
   As in dpmm_step1.sas, the range of the numerical columns is taken from the
   training data, because the private range estimation returns no bounds on
   700 records.

   Output in synthetic/full (3 files per degree):
   dpmm_privbayes_eps<0.1|5|100>_deg<1|2|3|4>_seed1.csv
   About 1.5 minutes per configuration. */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let outpath = &root/synthetic/full;
%let degrees = 4;

proc python;
submit;
import sys, time, warnings
sys.path.insert(0, SAS.symget("pylib"))
warnings.filterwarnings("ignore")
import pandas as pd
import dpmm
from dpmm.pipelines import PrivBayesPipeline
print("dpmm from", dpmm.__file__, "| pandas", pd.__version__)

df = pd.read_csv(SAS.symget("root") + "/data/german_credit_train.csv")
outdir = SAS.symget("outpath")
cat_cols = [c for c in df.columns if not pd.api.types.is_numeric_dtype(df[c])]
num_cols = [c for c in df.columns if c not in cat_cols]
for c in cat_cols:
    df[c] = df[c].astype("category")
domain = {c: {"lower": int(df[c].min()), "upper": int(df[c].max())} for c in num_cols}

seed = 1
for eps in [0.1, 5, 100]:
    for degree in [int(d) for d in SAS.symget("degrees").split()]:
        t0 = time.time()
        pipe = PrivBayesPipeline(
            epsilon=eps, delta=1e-5,
            proc_epsilon=0.1, binner_type="priv-tree", n_bins="auto",
            gen_kwargs={"n_iters": 5000, "degree": degree},
            compress=True, max_model_size=80)
        pipe.fit(df.copy(), domain=domain, random_state=seed)
        syn = pipe.generate(n_records=len(df), random_state=seed)
        name = "dpmm_privbayes_eps" + str(eps) + "_deg" + str(degree) + "_seed" + str(seed) + ".csv"
        syn.to_csv(outdir + "/" + name, index=False)
        print("WROTE", name, len(syn), "rows, share bad",
              round(float((syn["credit_risk"].astype(str) == "bad").mean()), 3),
              ",", round(time.time() - t0), "s")
endsubmit;
run;
