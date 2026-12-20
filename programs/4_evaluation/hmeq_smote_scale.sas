/*******************************************************************************
  hmeq_smote_scale.sas
  Does SMOTE in SAS help a scorecard when there are more real defaulters?
  (new section of Chapter 4 on a larger portfolio, and Section 5.2)
  On the German Credit data the low default setting keeps 10 to 54 real defaulters,
  while Aldermore found a gain from SMOTE only with 154 to 886 (Jardine and Budnyuk,
  2026, slide 18). This program repeats the design of low_default_scenarios.sas and
  evaluate_bank_measures.sas on SASHELP.HOMEEQUITY (HMEQ: 5,960 home equity loans,
  1,189 defaults, variable BAD), with more real defaulters:
    - stratified split by BAD, 70% training and 30% test (PROC SURVEYSELECT, seed 2026);
    - missing values: numerical variables replaced by the median of the training set,
      with a flag for the debt-to-income ratio (missing in about a fifth of the loans);
      REASON and JOB missing become the level "Missing";
    - low default levels: all good loans of the training set and 25, 50, 100, 200 or
      400 defaulters, five draws per level (seed 1000*draw + kept defaulters);
    - SMOTE (smote.smoteSample, k = min(5, defaulters - 1), seed = draw) brings the
      defaulters back to the number in the full training set, as for German Credit;
    - logistic regression with the penalised likelihood of Firth (maxiter 500) and a
      random forest (PROC FOREST, 300 trees, seed 12345), AUC on the test set;
    - paired bootstrap of the test set (1,000 resamples, seed 2026) for the gain of
      SMOTE over the reduced real data alone, per draw and averaged over draws.
  Variables not used: APPDATE, CITY, STATE, DIVISION, REGION.
  Outputs in &outpath:
    hmeq_scale_auc.csv      AUCs of every fit
    hmeq_scale_draws.csv    gain of SMOTE and 95% interval for each draw
    hmeq_scale_levels.csv   mean gain over draws and its interval
  Reset the SAS session before running it. About 10 to 20 minutes.
*******************************************************************************/
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let outpath = &root/results;
%let source  = sashelp.homeequity;

%let levels  = 25 50 100 200 400;
%let draws   = 5;

%let numv    = LOAN MORTDUE VALUE YOJ DEROG DELINQ CLAGE NINQ CLNO DEBTINC;
%let nomv    = REASON JOB DEBTINC_MISS;

cas mysess;
caslib _all_ assign;
libname mycas cas caslib=casuser;

/*---------------------------------------------------------------------------
  1. Data, split and missing values
---------------------------------------------------------------------------*/
data work.hmeq;
  set &source(keep=BAD &numv REASON JOB);
  length target $4 DEBTINC_MISS $3;
  target = ifc(BAD = 1, "bad", "good");
  DEBTINC_MISS = ifc(missing(DEBTINC), "yes", "no");
  if missing(REASON) then REASON = "Missing";
  if missing(JOB)    then JOB    = "Missing";
  drop BAD;
run;

proc sort data=work.hmeq; by target; run;
proc surveyselect data=work.hmeq out=work.split method=srs samprate=0.7
                  seed=2026 outall noprint;
  strata target;
run;
data work.train0 work.test0;
  set work.split;
  if selected then output work.train0; else output work.test0;
  drop selected;
run;

/* medians of the training set, applied to both sets */
proc stdize data=work.train0 out=work.train method=median reponly outstat=work._med;
  var &numv;
run;
proc stdize data=work.test0 out=work.test method=in(work._med) reponly;
  var &numv;
run;
data work.test; set work.test; tid = _n_; y = (target = "bad"); run;

proc sql noprint;
  select count(*) into :nbad_full trimmed from work.train where target = "bad";
  select count(*) into :ntest trimmed from work.test;
quit;
%put NOTE: training set &nbad_full defaulters, test set &ntest records.;

data work.train_good; set work.train; where target = "good"; run;
data work.train_bad;  set work.train; where target = "bad";  run;

/*---------------------------------------------------------------------------
  2. Fit both models on &trn, score the test set, keep the scores
---------------------------------------------------------------------------*/
proc delete data=work.scores work.aucs; run;

%macro auc(data, p, mvar);
  /* as in evaluate_bank_measures.sas: share of (defaulter, good) pairs ranked
     correctly, ties counted one half; records without a score are left out */
  proc sql noprint;
    select sum(case when a.&p > b.&p then 1 when a.&p = b.&p then 0.5 else 0 end) / count(*)
      into :&mvar trimmed
    from &data(where=(y = 1 and &p ne .)) as a,
         &data(where=(y = 0 and &p ne .)) as b;
  quit;
%mend;

%macro fit(trn=, level=, draw=, method=, nadd=);
  %global a_lr a_rf;
  %let a_lr = .; %let a_rf = .;
  proc delete data=work._lrsc work._rfsc; run;

  proc logistic data=&trn noprint;
    class &nomv / param=ref;
    model target(event="bad") = &numv &nomv / firth maxiter=500;
    score data=work.test out=work._lrsc;
  run;
  %if %sysfunc(exist(work._lrsc)) %then %do;
    data work._lrsc; set work._lrsc; p = P_bad; run;
    %auc(work._lrsc, p, a_lr);
  %end;

  proc casutil;
    droptable casdata="_trn" incaslib="casuser" quiet;
    droptable casdata="_tst" incaslib="casuser" quiet;
    droptable casdata="_rf"  incaslib="casuser" quiet;
    droptable casdata="_rfsc" incaslib="casuser" quiet;
  quit;
  data mycas._trn; set &trn; run;
  data mycas._tst; set work.test; run;
  proc forest data=mycas._trn ntrees=300 seed=12345;
    target target / level=nominal;
    input &numv / level=interval;
    input &nomv / level=nominal;
    savestate rstore=mycas._rf;
  run;
  proc astore;
    score data=mycas._tst rstore=mycas._rf out=mycas._rfsc copyvars=(tid y);
  run;
  data work._rfsc; set mycas._rfsc; p = P_targetbad; run;
  %if %sysfunc(exist(work._rfsc)) %then %do;
    %auc(work._rfsc, p, a_rf);
  %end;

  data work._a; length level $6 method $12;
    level="&level"; draw=&draw; method="&method"; synthetic_added=&nadd;
    AUC_logreg=&a_lr; AUC_rf=&a_rf; run;
  proc append base=work.aucs data=work._a force; run;
  %if &level ne full %then %do;
    data work._s1; length level $6 method $12 model $2;
      set work._lrsc(keep=tid y p); level="&level"; draw=&draw; method="&method";
      model="lr"; nadd=&nadd; run;
    data work._s2; length level $6 method $12 model $2;
      set work._rfsc(keep=tid y p); level="&level"; draw=&draw; method="&method";
      model="rf"; nadd=&nadd; run;
    proc append base=work.scores data=work._s1 force; run;
    proc append base=work.scores data=work._s2 force; run;
  %end;
%mend;

/*---------------------------------------------------------------------------
  3. SMOTE on the defaulters that are kept
---------------------------------------------------------------------------*/
%macro smote(intable=, nsamples=, k=, seed=);
  proc casutil; droptable casdata="_smout" incaslib="casuser" quiet; quit;
  proc datasets lib=work nolist nowarn; delete _sm; quit;
  proc cas;
    loadactionset "smote";
    smote.smoteSample /
      table      = {name="&intable", caslib="casuser"},
      inputs     = {"LOAN","MORTDUE","VALUE","YOJ","DEROG","DELINQ","CLAGE","NINQ",
                    "CLNO","DEBTINC","REASON","JOB","DEBTINC_MISS"},
      nominals   = {"REASON","JOB","DEBTINC_MISS"},
      numSamples = &nsamples,
      k          = &k,
      seed       = &seed,
      casOut     = {name="_smout", caslib="casuser", replace=true};
  run;
  quit;
  %if %sysfunc(exist(mycas._smout)) %then %do;
    data work._sm; set mycas._smout; length target $4; target = "bad"; run;
  %end;
  %else %put ERROR: SMOTE produced no table for seed &seed and &nsamples records.;
%mend;

/*---------------------------------------------------------------------------
  4. Levels and draws
---------------------------------------------------------------------------*/
%macro run_all;
  %local i k d nsyn kk nadd;
  %fit(trn=work.train, level=full, draw=0, method=real_only, nadd=0);
  %do i = 1 %to %sysfunc(countw(&levels));
    %let k = %scan(&levels, &i);
    %let nsyn = %eval(&nbad_full - &k);
    %let kk = %sysfunc(min(5, %eval(&k - 1)));
    %do d = 1 %to &draws;
      proc surveyselect data=work.train_bad out=work._keep method=srs
                        sampsize=&k seed=%eval(1000 * &d + &k) noprint; run;
      data work._red; set work.train_good work._keep; run;
      %fit(trn=work._red, level=n&k, draw=&d, method=real_only, nadd=0);

      proc casutil; droptable casdata="_kb" incaslib="casuser" quiet; quit;
      data mycas._kb; set work._keep; run;
      %smote(intable=_kb, nsamples=&nsyn, k=&kk, seed=&d);
      %if %sysfunc(exist(work._sm)) %then %do;
        data work._aug; set work._red work._sm(keep=target &numv &nomv); run;
        proc sql noprint; select count(*) into :nadd trimmed from work._sm; quit;
        %fit(trn=work._aug, level=n&k, draw=&d, method=smote, nadd=&nadd);
      %end;
      %put NOTE: level &k draw &d done.;
    %end;
  %end;
%mend;
%run_all;

proc export data=work.aucs outfile="&outpath/hmeq_scale_auc.csv" dbms=csv replace; run;

/*---------------------------------------------------------------------------
  5. Paired bootstrap of the test set
---------------------------------------------------------------------------*/
proc python;
submit;
import numpy as np
import pandas as pd

def wauc(s, y, W):
    """Weighted AUC for each row of W (B x n). s scores (n), y 0/1 (n).
    Records with weight 0 are ignored; ties count one half."""
    order = np.argsort(s, kind="stable")
    ss = s[order]
    starts = np.r_[0, np.flatnonzero(np.diff(ss)) + 1]
    Ws = W[:, order]
    yp = (y[order] == 1).astype(float); yn = 1.0 - yp
    Wp = np.add.reduceat(Ws * yp, starts, axis=1)
    Wn = np.add.reduceat(Ws * yn, starts, axis=1)
    below = np.cumsum(Wn, axis=1) - Wn
    num = (Wp * (below + 0.5 * Wn)).sum(axis=1)
    den = Wp.sum(axis=1) * Wn.sum(axis=1)
    with np.errstate(invalid="ignore", divide="ignore"):
        return num / den

def paired_bootstrap(scores, B=1000, seed=2026, n_test=300):
    """scores: columns level, draw, method, model, nadd, tid, y, p.
    For each level, model, method and draw: AUC gain of method over real_only on the
    test records scored by both, with a paired bootstrap of the test set. The same
    resamples are used for all draws, so the mean gain over draws also has an interval."""
    rng = np.random.default_rng(seed)
    W = np.stack([np.bincount(rng.integers(0, n_test, n_test), minlength=n_test) for _ in range(B)]).astype(float)
    per_draw, per_level = [], []
    scores = scores.copy()
    scores["tid"] = scores["tid"].astype(int) - 1
    for (level, model), g in scores.groupby(["level", "model"]):
        base = g[g.method == "real_only"]
        for method in sorted(set(g.method) - {"real_only"}):
            gains_b, gains_pt, nd = [], [], 0
            for draw in sorted(set(g[g.method == method].draw)):
                a = g[(g.method == method) & (g.draw == draw)]
                b = base[base.draw == draw]
                if len(a) == 0 or len(b) == 0 or a.nadd.iloc[0] == 0:
                    continue
                sa = np.full(n_test, np.nan); sa[a.tid.values] = a.p.values
                sb = np.full(n_test, np.nan); sb[b.tid.values] = b.p.values
                y = np.zeros(n_test); y[b.tid.values] = b.y.values
                ok = ~np.isnan(sa) & ~np.isnan(sb)
                Wm = W * ok; one = ok[None, :].astype(float)
                ga = wauc(np.nan_to_num(sa), y, Wm) - wauc(np.nan_to_num(sb), y, Wm)
                pt = (wauc(np.nan_to_num(sa), y, one) - wauc(np.nan_to_num(sb), y, one))[0]
                gains_b.append(ga); gains_pt.append(pt); nd += 1
                per_draw.append(dict(level=level, model=model, method=method, draw=draw,
                                     scored=int(ok.sum()), gain=round(pt, 4),
                                     ci_lo=round(float(np.nanpercentile(ga, 2.5)), 4),
                                     ci_hi=round(float(np.nanpercentile(ga, 97.5)), 4)))
            if nd:
                mb = np.nanmean(np.stack(gains_b), axis=0)
                per_level.append(dict(level=level, model=model, method=method, draws=nd,
                                      mean_gain=round(float(np.mean(gains_pt)), 4),
                                      ci_lo=round(float(np.nanpercentile(mb, 2.5)), 4),
                                      ci_hi=round(float(np.nanpercentile(mb, 97.5)), 4),
                                      draws_ci_above_0=sum(1 for r in per_draw[-nd:] if r["ci_lo"] > 0),
                                      draws_ci_below_0=sum(1 for r in per_draw[-nd:] if r["ci_hi"] < 0)))
    return pd.DataFrame(per_draw), pd.DataFrame(per_level)

outpath = SAS.symget("outpath")
ntest = int(SAS.symget("ntest"))
sc = SAS.sd2df("work.scores")
for c in ["level", "method", "model"]:
    sc[c] = sc[c].astype(str).str.strip()
d, l = paired_bootstrap(sc, B=1000, seed=2026, n_test=ntest)
d.to_csv(outpath + "/hmeq_scale_draws.csv", index=False)
l.to_csv(outpath + "/hmeq_scale_levels.csv", index=False)
print(l.to_string())
endsubmit;
run;

proc print data=work.aucs noobs; format AUC_: 8.3; run;
cas mysess terminate;
