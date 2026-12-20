/* Reset the SAS session before running this program.
   dpmm_wine_repeat.sas
   Repetition of the check of the note by Budnyuk (2025) on its own data
   (Section 4.5.5). dpmm_wine_check.sas ran each configuration once, with seed 1, and
   on degree 3 the thesis and the note disagree: the note reports a mean accuracy of
   about 54 per cent, while in the check degree 3 is the worst configuration at
   epsilon 0.1 and the best at epsilon 100. Since the noise of dpmm changes at every
   training even with the same seed (Section 4.5.6), one run may mislead. This program
   trains degrees 1, 2 and 3 at epsilon 5 and 100 with seeds 2 and 3, with the same
   settings and classifiers as dpmm_wine_check.sas, so that each configuration has
   three runs together with the first one. Degree 4 is not run (it hung on the SAS
   server at epsilon 0.1).
   Run only after dpmm_step0.sas has printed DPMM IMPORT OK.
   Input: the three files of data/wine. About 75 to 155 seconds per configuration,
   12 configurations: 15 to 30 minutes.
   Progress: data/wine_repeat_progress.txt
   Output: data/wine_privbayes_repeat.csv, rewritten after each configuration. */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */

proc python;
submit;
import sys, json, time, warnings, os
root = SAS.symget("root")
prog = root + "/results/wine_repeat_progress.txt"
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
out = root + "/results/wine_privbayes_repeat.csv"
configs = [(e, g, s) for s in [2, 3] for e in [5, 100] for g in [1, 2, 3]]
pd.DataFrame(rows).to_csv(out, index=False)
for eps, degree, seed in configs:
    label = "eps" + str(eps) + "_deg" + str(degree) + "_seed" + str(seed)
    step("start " + label)
    t0 = time.time()
    try:
        pipe = PrivBayesPipeline(
            epsilon=eps, delta=1e-5,
            proc_epsilon=0.1, binner_type="priv-tree", n_bins="auto",
            gen_kwargs={"n_iters": 5000, "degree": degree},
            compress=True, max_model_size=80)
        pipe.fit(d.copy(), domain=domain, random_state=seed)
        syn = pipe.generate(n_records=len(d), random_state=seed)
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
