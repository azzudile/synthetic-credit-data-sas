/* Reset the SAS session before running this program.
   dpmm_privbayes_high_eps.sas
   Does PrivBayes of dpmm also copy training records at very high epsilon?
   (Sections 4.5.5 and 5.4)
   Up to epsilon 100, the range of Budnyuk (2025), PrivBayes of dpmm produced no
   exact copy of a training record on the German Credit data. The copy found in this
   thesis comes from PrivBayes of SAS Data Maker at epsilon 10,000. This program runs
   PrivBayes of dpmm at epsilon 1,000 and 10,000, with degree 3 (2 parents) and
   degree 4 (3 parents, as in Data Maker), seed 1, with the same settings as
   dpmm_privbayes.sas, and measures the privacy of the files with the code and the
   samples of evaluate_synthetic_data.sas.
   Run it only after dpmm_step0.sas has printed DPMM IMPORT OK.

   Step 1 (PROC PYTHON): generates
     dpmm_privbayes_eps1000_deg3_seed1.csv, dpmm_privbayes_eps1000_deg4_seed1.csv,
     dpmm_privbayes_eps10000_deg3_seed1.csv, dpmm_privbayes_eps10000_deg4_seed1.csv
     in synthetic/full. A configuration that stops with an error is recorded in
     the progress file and skipped. About 1.5 minutes per configuration; on the
     wine data degree 4 once hung, so the two configurations with degree 4 run last.
     Progress: results/dpmm_high_eps_progress.txt
   Step 2 (SAS, PROC IML): for these files, and as a check for the files already
   evaluated (dpmm at epsilon 100 with degree 3 and 4, Data Maker PrivBayes at the
   control), the share of defaulters, the exact copies of training records, the DCR
   share and the membership inference AUC. The values of the three files already
   evaluated must match results_by_run.csv (Data Maker control: one copy, MIA 0.762).
   Output: results/dpmm_privbayes_high_eps.csv                                      */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath  = &root/data;
%let synpath = &root/synthetic/full;

/*---------------------------------------------------------------------------
  Step 1. Generation
---------------------------------------------------------------------------*/
proc python;
submit;
import sys, time, os, warnings
root = SAS.symget("root")
prog = root + "/results/dpmm_high_eps_progress.txt"
def step(msg):
    with open(prog, "a") as f:
        f.write(time.strftime("%H:%M:%S") + " pid " + str(os.getpid()) + " " + msg + "\n")
step("python started")
sys.path.insert(0, SAS.symget("pylib"))
warnings.filterwarnings("ignore")
import pandas as pd
from dpmm.pipelines import PrivBayesPipeline
step("imports done")

df = pd.read_csv(root + "/data/german_credit_train.csv")
outdir = SAS.symget("synpath")
cat_cols = [c for c in df.columns if not pd.api.types.is_numeric_dtype(df[c])]
num_cols = [c for c in df.columns if c not in cat_cols]
for c in cat_cols:
    df[c] = df[c].astype("category")
domain = {c: {"lower": int(df[c].min()), "upper": int(df[c].max())} for c in num_cols}

seed = 1
for eps, degree in [(1000, 3), (10000, 3), (1000, 4), (10000, 4)]:
    name = "dpmm_privbayes_eps" + str(eps) + "_deg" + str(degree) + "_seed" + str(seed) + ".csv"
    step("start " + name)
    t0 = time.time()
    try:
        pipe = PrivBayesPipeline(
            epsilon=eps, delta=1e-5,
            proc_epsilon=0.1, binner_type="priv-tree", n_bins="auto",
            gen_kwargs={"n_iters": 5000, "degree": degree},
            compress=True, max_model_size=80)
        pipe.fit(df.copy(), domain=domain, random_state=seed)
        syn = pipe.generate(n_records=len(df), random_state=seed)
        syn.to_csv(outdir + "/" + name, index=False)
        step("done " + name + " (" + str(round(time.time() - t0)) + " s)")
    except Exception as e:
        step("ERROR " + name + ": " + repr(e)[:200])
step("finished")
endsubmit;
run;

/*---------------------------------------------------------------------------
  Step 2. Privacy measures, as in evaluate_synthetic_data.sas
---------------------------------------------------------------------------*/
%let interval = duration_months credit_amount age_years;
%let ordinal  = installment_rate_pct residence_since existing_credits num_dependents;
%let numvars  = &interval &ordinal;
%let nominal  = checking_account credit_history purpose savings_account
                employment_since personal_status_sex other_debtors property
                other_installment_plans housing job telephone foreign_worker;

proc import datafile="&inpath/german_credit_train.csv" out=work.train
            dbms=csv replace; guessingrows=max; run;
proc import datafile="&inpath/german_credit_test.csv"  out=work.test
            dbms=csv replace; guessingrows=max; run;
proc surveyselect data=work.train out=work.members method=srs
                  sampsize=300 seed=2026 noprint; run;

proc delete data=work.high_results; run;

%macro priv(file=);
  %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
    %put WARNING: &file not found, skipped.;
    %return;
  %end;
  proc import datafile="&synpath/&file" out=work._syn dbms=csv replace;
    guessingrows=max; run;
  proc sql noprint;
    select mean(strip(credit_risk) = "bad") into :bad trimmed from work._syn;
  quit;

  proc iml;
    numv = {&numvars};  catv = {&nominal};
    use work._syn;    read all var numv into Sn; read all var catv into Sc; close work._syn;
    use work.train;   read all var numv into Rn; read all var catv into Rc; close work.train;
    use work.members; read all var numv into Mn; read all var catv into Mc; close work.members;
    use work.test;    read all var numv into Hn; read all var catv into Hc; close work.test;

    rng = Rn[<>,] - Rn[><,];
    rng = choose(rng = 0, 1, rng);
    np  = ncol(numv) + ncol(catv);

    start mind(xn, xc, Yn, Yc) global(rng, np);
      n = nrow(Yn);
      d = ( (abs(Yn - repeat(xn, n, 1)) / repeat(rng, n, 1))[,+]
          + (Yc ^= repeat(xc, n, 1))[,+] ) / np;
      return( d[><] );
    finish;

    nS = nrow(Sn);
    dE = j(nS, 1, .); dM = j(nS, 1, .); dH = j(nS, 1, .);
    do i = 1 to nS;
      dE[i] = mind(Sn[i,], Sc[i,], Rn, Rc);
      dM[i] = mind(Sn[i,], Sc[i,], Mn, Mc);
      dH[i] = mind(Sn[i,], Sc[i,], Hn, Hc);
    end;
    copies = (dE < 1e-9)[+];
    dcr    = ((dM < dH) + 0.5 # (dM = dH))[:];
    sm = j(nrow(Mn), 1, .);  sh = j(nrow(Hn), 1, .);
    do i = 1 to nrow(Mn); sm[i] = -mind(Mn[i,], Mc[i,], Sn, Sc); end;
    do i = 1 to nrow(Hn); sh[i] = -mind(Hn[i,], Hc[i,], Sn, Sc); end;
    D   = repeat(sm, 1, nrow(sh)) - repeat(sh`, nrow(sm), 1);
    mia = ((D > 0) + 0.5 # (D = 0))[:];

    call symputx("n", nS);
    call symputx("copies", copies);
    call symputx("dcr", dcr);
    call symputx("mia", mia);
  quit;

  data work._row;
    length file $60;
    file = "&file"; records = &n; share_bad = &bad;
    exact_copies = &copies; DCR_share = &dcr; MIA_AUC = &mia;
  run;
  proc append base=work.high_results data=work._row force; run;
  %put NOTE: privacy measures done for &file;
%mend;

/* files already evaluated: their values must match results_by_run.csv */
%priv(file=dm_diag_privbayes_eps10000_seed1.csv);
%priv(file=dpmm_privbayes_eps100_deg3_seed1.csv);
%priv(file=dpmm_privbayes_eps100_deg4_seed1.csv);
/* new files */
%priv(file=dpmm_privbayes_eps1000_deg3_seed1.csv);
%priv(file=dpmm_privbayes_eps10000_deg3_seed1.csv);
%priv(file=dpmm_privbayes_eps1000_deg4_seed1.csv);
%priv(file=dpmm_privbayes_eps10000_deg4_seed1.csv);

proc export data=work.high_results outfile="&root/results/dpmm_privbayes_high_eps.csv"
            dbms=csv replace; run;
proc print data=work.high_results noobs; format _numeric_ 8.3; run;
