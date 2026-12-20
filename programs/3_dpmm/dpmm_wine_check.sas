/* Reset the SAS session before running this program.
   dpmm_wine_check.sas
   Check of the note by Budnyuk (2025) on its own data. PrivBayes of dpmm is run on
   the wine data of the dpmm repository (examples/wine: wine.pkl.gz, 5,197 records;
   wine_test.pkl.gz, 1,300 records; wine_bounds.json), with the values of the note,
   epsilon 0.1, 5 and 100 and degree 1, 2 and 3, optionally degree 4 (= 3 parents, as in
   Data Maker), seed 1, and the other settings of the PrivBayes example of the
   repository (same as dpmm_privbayes.sas). In dpmm the degree is the size of the
   largest clique, so a variable has degree - 1 parents and degree 1 gives
   independent columns.

   As in the note, three classifiers with default settings (logistic regression,
   decision tree, random forest of scikit-learn) are trained on each synthetic set
   to predict the binary column quality and tested on wine_test; their accuracy is
   reported together with the share of test wines they predict as quality 1 and,
   for the logistic regression and the forest, the AUC. The first row is the same
   models trained on the real data. Also reported: the share of quality 1 in the
   synthetic data and the mean absolute Spearman correlation between the eleven
   numerical columns, in the real and in the synthetic data.

   Run only after dpmm_step0.sas has printed DPMM IMPORT OK.
   Input: the three files above in data/wine.
   Progress: data/wine_privbayes_progress.txt (start and end time of each configuration).
   Output: data/wine_privbayes_check.csv, rewritten after each configuration (one row per configuration; a
   configuration that stops with an error has the message in the column error). */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
/* Degree 4 is skipped by default: on the SAS server, degree 4 at epsilon 0.1 started and never
   finished (no error, no output), while degrees 1 to 3 take about 75 to 100 seconds each.
   The note uses degrees 1 to 3 only. Set to yes to try degree 4 after all the others. */
%let run_deg4 = no;

proc python;
submit;
import sys, json, time, warnings, os
root = SAS.symget("root")
prog = root + "/results/wine_privbayes_progress.txt"
def step(msg):
    # one line per step, written at once, to see where the program is while it runs
    with open(prog, "a") as f:
        f.write(time.strftime("%H:%M:%S") + " pid " + str(os.getpid()) + " " + msg + "\n")
step("python started")
sys.path.insert(0, SAS.symget("pylib"))
warnings.filterwarnings("ignore")
import numpy as np
import pandas as pd
from dpmm.pipelines import PrivBayesPipeline
from sklearn.linear_model import LogisticRegression
from sklearn.tree import DecisionTreeClassifier
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import roc_auc_score
step("imports done")

d = pd.read_pickle(root + "/data/wine/wine.pkl.gz")
t = pd.read_pickle(root + "/data/wine/wine_test.pkl.gz")
with open(root + "/data/wine/wine_bounds.json") as f:
    domain = json.load(f)
step("data read: " + str(d.shape) + " training, " + str(t.shape) + " test")
num = [c for c in d.columns if c not in ("type", "quality")]
xcols = pd.get_dummies(d.drop(columns="quality"), drop_first=True).columns

def X(z):
    return pd.get_dummies(z.drop(columns="quality"), drop_first=True).reindex(columns=xcols, fill_value=0).astype(float)

def y(z):
    return z["quality"].astype(int)

iu = np.triu_indices(len(num), 1)
rc = d[num].corr(method="spearman").to_numpy()

def evaluate(train, label):
    r = dict(config=label, share_quality1=round(float(y(train).mean()), 3),
             mean_abs_spearman_real=round(float(np.abs(rc[iu]).mean()), 3))
    sc = train[num].astype(float).corr(method="spearman").to_numpy()
    r["mean_abs_spearman_syn"] = round(float(np.nan_to_num(np.abs(sc[iu])).mean()), 3)
    r["mean_abs_diff_spearman"] = round(float(np.nan_to_num(np.abs(sc[iu] - rc[iu])).mean()), 3)
    for n, m in [("lr", LogisticRegression()), ("dt", DecisionTreeClassifier(random_state=1)),
                 ("rf", RandomForestClassifier(random_state=1))]:
        if y(train).nunique() < 2:
            r["acc_" + n] = None
            continue
        m.fit(X(train), y(train))
        pred = m.predict(X(t))
        r["acc_" + n] = round(float((pred == y(t)).mean()), 3)
        r["share_pred1_" + n] = round(float(pred.mean()), 3)
        if n in ("lr", "rf"):
            r["auc_" + n] = round(float(roc_auc_score(y(t), m.predict_proba(X(t))[:, 1])), 3)
    return r

step("evaluating the real data")
rows = [evaluate(d, "real")]
step("real data done")
rows[0]["share_quality1_test"] = round(float(y(t).mean()), 3)
print(rows[-1])
out = root + "/results/wine_privbayes_check.csv"
configs = [(e, g) for e in [0.1, 5, 100] for g in [1, 2, 3]]
if SAS.symget("run_deg4").strip().lower() == "yes":
    configs += [(e, 4) for e in [0.1, 5, 100]]
pd.DataFrame(rows).to_csv(out, index=False)
for eps, degree in configs:
    label = "eps" + str(eps) + "_deg" + str(degree)
    step("start " + label)
    t0 = time.time()
    try:
        pipe = PrivBayesPipeline(
            epsilon=eps, delta=1e-5,
            proc_epsilon=0.1, binner_type="priv-tree", n_bins="auto",
            gen_kwargs={"n_iters": 5000, "degree": degree},
            compress=True, max_model_size=80)
        pipe.fit(d.copy(), domain=domain, random_state=1)
        syn = pipe.generate(n_records=len(d), random_state=1)
        r = evaluate(syn, label)
    except Exception as e:
        r = dict(config=label, error=repr(e)[:200])
    r["seconds"] = round(time.time() - t0)
    rows.append(r)
    print(r)
    # the file is rewritten after every configuration, so a stopped run keeps what it has done
    pd.DataFrame(rows).to_csv(out, index=False)
    step("done " + label + " (" + str(r["seconds"]) + " s)")

print(pd.DataFrame(rows).to_string())
step("finished")
endsubmit;
run;
