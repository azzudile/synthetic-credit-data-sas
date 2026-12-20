/* Reset the SAS session before running this program.
   dpmm, step 1: MST of dpmm (sassoftware/dpmm, Mahiou et al., 2025) on the
   German Credit training data, four configurations, seed 1. Run it only after
   dpmm_step0.sas has printed DPMM IMPORT OK. Output in synthetic/full:
   dpmm_mst_eps10000_default_seed1.csv, dpmm_mst_eps10000_uniform100_seed1.csv,
   dpmm_mst_eps1_default_seed1.csv, dpmm_mst_eps1_uniform100_seed1.csv
   default    = PrivTree bins, number of bins auto, preprocessing budget 0.1
   uniform100 = 100 bins of equal width, no preprocessing budget (closest to Data Maker)
   The range of the numerical columns is taken from the training data, as Data Maker
   presumably does: the private range estimation of dpmm returns no bounds on 700
   records with its default budget. About 2 to 3 minutes per configuration. */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let outpath = &root/synthetic/full;

proc python;
submit;
import sys, time, warnings
sys.path.insert(0, SAS.symget("pylib"))
warnings.filterwarnings("ignore")
import pandas as pd
import dpmm, networkx
from dpmm.pipelines import MSTPipeline
import dpmm.models.base.mbi.graphical_model as gm
print("dpmm from", dpmm.__file__, "| pandas", pd.__version__, "| networkx", networkx.__version__, "| final patch:", "sorted(groups)" in open(gm.__file__).read())

df = pd.read_csv(SAS.symget("root") + "/data/german_credit_train.csv")
outdir = SAS.symget("outpath")
cat_cols = [c for c in df.columns if not pd.api.types.is_numeric_dtype(df[c])]
num_cols = [c for c in df.columns if c not in cat_cols]
for c in cat_cols:
    df[c] = df[c].astype("category")
domain = {c: {"lower": int(df[c].min()), "upper": int(df[c].max())} for c in num_cols}

configs = [(10000, "default"), (10000, "uniform100"), (1, "default"), (1, "uniform100")]
seed = 1
for eps, binning in configs:
    kw = dict(epsilon=eps, delta=1e-5)
    if binning == "uniform100":
        kw.update(binner_type="uniform", proc_epsilon=None, n_bins=100)
    t0 = time.time()
    pipe = MSTPipeline(**kw)
    pipe.fit(df.copy(), domain=domain, random_state=seed)
    syn = pipe.generate(n_records=len(df), random_state=seed)
    name = "dpmm_mst_eps" + str(eps) + "_" + binning + "_seed" + str(seed) + ".csv"
    syn.to_csv(outdir + "/" + name, index=False)
    print("WROTE", name, len(syn), "rows,", round(time.time() - t0), "s")
endsubmit;
run;
