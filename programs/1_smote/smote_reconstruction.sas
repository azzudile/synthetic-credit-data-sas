/*******************************************************************************
  smote_reconstruction.sas

  Reconstruction attack against the SMOTE files of the thesis, with the
  ReconSMOTE attack of Ganev et al. (2026), "SMOTE and mirrors: Exposing
  privacy leakage from synthetic minority oversampling", ICLR 2026.
  Code: sascommunities/smote-mirrors, code/attacks/smote_reconstruction_
  attack.py and code/attacks/utils.py, Copyright 2026 SAS Institute Inc.,
  Apache License 2.0.

  Idea of the attack: every SMOTE record lies on the segment between a real
  defaulter and one of its neighbours. When three or more synthetic records
  lie on the same segment, the attacker finds the line; where several lines
  meet, there is a real defaulter. The attack uses only the synthetic file.
  It works on the variables that SMOTE interpolates, here the seven numeric
  columns; the categories of the SAS files are not used (Section 4.3.3 shows
  that they do not come from the neighbours).

  Changes to the original code, which does not change the logic:
  - the nearest-neighbour search of scikit-learn is replaced by a direct
    computation with numpy (at most a few thousand records), so that the
    program needs only numpy and pandas;
  - the attack is run twice: on the original units with the tolerances of
    the original code (1e-12), and on columns standardised with the mean and
    standard deviation of the synthetic file (an affine change of scale
    keeps points on a line on a line), with a line tolerance of 1e-9;
  - a reconstructed point counts as a real defaulter when all seven values
    agree with those of a real defaulter within 1e-6.

  Files attacked
  A. Full training data (210 real defaulters), SMOTE regenerated here with
     the settings of the thesis (action smote.smoteSample, k = 5, seeds 1-3)
     WITHOUT the rounding to integers that the published files have, for
     three numbers of synthetic records: 280 (the thesis, 1.33 per real
     defaulter), 1,050 (5 per real defaulter) and 4,200 (20 per real one).
  B. Low default sets (10, 26 or 54 real defaulters), SMOTE regenerated with
     the same seed (= draw), k and number of records as in
     low_default_scenarios.sas, again without rounding. SMOTE is
     deterministic for a given seed and input, so these are the published
     files before rounding.
  C. The published files, rounded to integers: smote_seed1-3.csv,
     ld_<level>_r<draw>_smote.csv and the SMOTE files of SAS Data Maker
     (dm_smote_seed1-3.csv).

  Output in &outpath: smote_reconstruction.csv, one row per file:
    group, file, real defaulters, synthetic records, ratio, and for each of
    the two runs (_raw, _std): lines found, points reconstructed, true
    positives, precision (share of reconstructed points that are real
    defaulters) and recall (share of real defaulters reconstructed).
*******************************************************************************/
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let synpath = &root/synthetic/full;
%let ldpath  = &root/synthetic/low_default;
%let outpath = &root/results;

%let interval = duration_months credit_amount age_years;
%let ordinal  = installment_rate_pct residence_since existing_credits num_dependents;

cas mysess;
libname mycas cas caslib=casuser;
options obs=max replace nosyntaxcheck;

proc import datafile="&root/data/german_credit_train.csv" out=work.train dbms=csv replace;
  guessingrows=max; run;
data work.real_full; set work.train(keep=&interval &ordinal credit_risk);
  if credit_risk = "bad"; drop credit_risk; run;

/* list of the files to attack, filled by the macros below */
data work.manifest;
  length grp $12 label $40 syn $200 real $40 kind $8;
  stop;
run;
%macro addrow(grp=, label=, syn=, real=, kind=);
  data work._m; length grp $12 label $40 syn $200 real $40 kind $8;
    grp = "&grp"; label = "&label"; syn = "&syn"; real = "&real"; kind = "&kind"; run;
  proc append base=work.manifest data=work._m force; run;
%mend;

/* SMOTE with the settings of low_default_scenarios.sas, kept unrounded */
%macro smote_raw(intable=, nsamples=, k=5, seed=, out=);
  proc casutil; droptable casdata="_smraw" incaslib="casuser" quiet; quit;
  proc cas;
    loadactionset "smote";
    smote.smoteSample /
      table      = {name="&intable", caslib="casuser"},
      inputs     = {"duration_months","credit_amount","age_years",
                    "installment_rate_pct","residence_since","existing_credits","num_dependents",
                    "checking_account","credit_history","purpose","savings_account",
                    "employment_since","personal_status_sex","other_debtors","property",
                    "other_installment_plans","housing","job","telephone","foreign_worker"},
      nominals   = {"checking_account","credit_history","purpose","savings_account",
                    "employment_since","personal_status_sex","other_debtors","property",
                    "other_installment_plans","housing","job","telephone","foreign_worker"},
      numSamples = &nsamples, k = &k, seed = &seed,
      casOut     = {name="_smraw", caslib="casuser", replace=true};
  run;
  quit;
  proc delete data=work.&out; run;
  %if %sysfunc(exist(mycas._smraw)) %then %do;
    data work.&out; set mycas._smraw(keep=&interval &ordinal); run;
  %end;
  %else %put ERROR: SMOTE produced no table for &out;
%mend;

/*---------------------------------------------------------------------------
  A. Full training data, unrounded, three ratios
---------------------------------------------------------------------------*/
proc casutil; droptable casdata="rec_bad" incaslib="casuser" quiet; quit;
data mycas.rec_bad; set work.train; if credit_risk = "bad"; run;

%macro part_a;
  %local s n i_;
  %do s = 1 %to 3;
    %do i_ = 1 %to 3;
      %let n = %scan(280 1050 4200, &i_);
      %smote_raw(intable=rec_bad, nsamples=&n, k=5, seed=&s, out=raw_full_n&n._s&s);
      %addrow(grp=A_unrounded, label=full_n&n._seed&s, syn=work.raw_full_n&n._s&s,
              real=work.real_full, kind=work);
    %end;
  %end;
%mend;
%part_a;

/*---------------------------------------------------------------------------
  B. Low default sets, unrounded, same seed and size as the published files
---------------------------------------------------------------------------*/
%macro part_b;
  %local i_ lab nbad r k nsyn f;
  %do i_ = 1 %to 3;
    %let lab  = %scan(p10 p05 p02, &i_);
    %let nbad = %scan(54 26 10, &i_);
    %let nsyn = %eval(210 - &nbad);
    %let k    = %sysfunc(min(5, %eval(&nbad - 1)));
    %do r = 1 %to 5;
      %let f = &ldpath/ld_&lab._r&r._real.csv;
      %if %sysfunc(fileexist(&f)) %then %do;
        proc import datafile="&f" out=work._ldr dbms=csv replace; guessingrows=max; run;
        data work.real_&lab._r&r; set work._ldr(keep=&interval &ordinal credit_risk);
          if credit_risk = "bad"; drop credit_risk; run;
        proc casutil; droptable casdata="rec_ldb" incaslib="casuser" quiet; quit;
        data mycas.rec_ldb; set work._ldr; if credit_risk = "bad"; run;
        %smote_raw(intable=rec_ldb, nsamples=&nsyn, k=&k, seed=&r, out=raw_&lab._r&r);
        %addrow(grp=B_unrounded, label=ld_&lab._r&r, syn=work.raw_&lab._r&r,
                real=work.real_&lab._r&r, kind=work);
        /* C. the published, rounded file of the same draw */
        %if %sysfunc(fileexist(&ldpath/ld_&lab._r&r._smote.csv)) %then %do;
          %addrow(grp=C_published, label=ld_&lab._r&r._smote, syn=&ldpath/ld_&lab._r&r._smote.csv,
                  real=work.real_&lab._r&r, kind=csv);
        %end;
      %end;
    %end;
  %end;
%mend;
%part_b;

/*---------------------------------------------------------------------------
  C. Published files of the full training data (SAS and Data Maker)
---------------------------------------------------------------------------*/
%macro part_c;
  %local s;
  %do s = 1 %to 3;
    %if %sysfunc(fileexist(&synpath/smote_seed&s..csv)) %then %do;
      %addrow(grp=C_published, label=smote_seed&s, syn=&synpath/smote_seed&s..csv,
              real=work.real_full, kind=csv);
    %end;
    %if %sysfunc(fileexist(&synpath/dm_smote_seed&s..csv)) %then %do;
      %addrow(grp=C_published, label=dm_smote_seed&s, syn=&synpath/dm_smote_seed&s..csv,
              real=work.real_full, kind=csv);
    %end;
  %end;
%mend;
%part_c;

/*---------------------------------------------------------------------------
  The attack (Python, numpy and pandas only)
---------------------------------------------------------------------------*/
proc python;
submit;
import numpy as np
import pandas as pd

cols = (SAS.symget("interval") + " " + SAS.symget("ordinal")).split()
outpath = SAS.symget("outpath")


def _kneighbors(X, x, n):
    d = np.sqrt(((X - x) ** 2).sum(axis=1))
    return np.argsort(d, kind="stable")[:n]

def check_collinear(a, b, c, line_eps=1e-12):
    ab = b - a; ac = c - a
    nab = np.linalg.norm(ab); nac = np.linalg.norm(ac)
    if nab == 0 or nac == 0:
        return False
    cos_theta = np.dot(ab, ac) / (nab * nac)
    return np.abs(np.abs(cos_theta) - 1) < line_eps

def find_intersection_point(points_i, points_j, line_eps=1e-12):
    p1 = np.mean(points_i, axis=0); v1 = points_i[0] - p1
    p2 = np.mean(points_j, axis=0); v2 = points_j[0] - p2
    A = np.column_stack((v1, -v2)); b = p2 - p1
    try:
        a_, b_ = np.linalg.lstsq(A, b, rcond=None)[0]
        pi = p1 + a_ * v1; pj = p2 + b_ * v2
        if np.allclose(pi, pj, atol=line_eps):
            return True, pi
        return False, None
    except np.linalg.LinAlgError:
        return False, None

def find_line(i, nbs, X, line_eps=1e-12):
    for idx_j, j in enumerate(nbs):
        for k in nbs[idx_j + 1:]:
            a, b, c = X[i], X[j], X[k]
            if check_collinear(a, b, c, line_eps):
                return j, k, a, b, c
    return None

def smote_reconstruction_attack(X_minority, k=5, r=5, nbs_multiple=2, inter_multiple=3, line_eps=1e-12):
    N, d = X_minority.shape
    lines, mids = [], []
    k_nbs = min(int(nbs_multiple * k * r + 1), N)
    visited = set()
    for i in range(N):
        if i in visited:
            continue
        visited.add(i)
        nbs = _kneighbors(X_minority, X_minority[i], k_nbs)[1:]
        nbs = [j for j in nbs if j not in visited]
        res = find_line(i, nbs, X_minority, line_eps)
        if res:
            j, kk, a, b, _ = res
            lines.append(set([i, j, kk])); visited.update([j, kk])
            for l in nbs:
                if l in [i, j, kk]:
                    continue
                if check_collinear(a, b, X_minority[l], line_eps):
                    lines[-1].add(l); visited.add(l)
            mids.append(np.mean(X_minority[list(lines[-1])], axis=0))
    mids = np.array(mids)
    if len(mids) == 0:
        return np.empty((0, d)), 0
    rec, inter = [], []
    k_m = min(int(nbs_multiple * k + 1), len(mids))
    seen = set()
    for i, m in enumerate(mids):
        for j in _kneighbors(mids, m, k_m)[1:]:
            t = (min(i, j), max(i, j))
            if t in seen:
                continue
            seen.add(t)
            ok, p = find_intersection_point(X_minority[list(lines[i])], X_minority[list(lines[j])], line_eps)
            if ok:
                for idx, q in enumerate(rec):
                    if np.allclose(p, q, atol=line_eps):
                        inter[idx].add(t); break
                else:
                    rec.append(p); inter.append(set([t]))
    keep = [i for i, s in enumerate(inter) if len(s) >= inter_multiple]
    rec = np.array([rec[i] for i in keep]) if keep else np.empty((0, d))
    return rec, len(lines)

def calculate_scores(X_real_minority, predictions, atol):
    if len(predictions) == 0:
        return 0, 0.0, 0.0
    Xu = np.unique(X_real_minority, axis=0)
    dup = np.all(np.isclose(predictions[:, None], predictions[None, :], atol=atol), axis=2)
    np.fill_diagonal(dup, False)
    pu = predictions[~np.any(np.triu(dup), axis=1)]
    matches = np.all(np.isclose(pu[:, None, :], Xu[None, :, :], atol=atol), axis=2)
    tp = int(np.sum(np.any(matches, axis=1)))
    return tp, tp / len(predictions), tp / len(Xu)

man = SAS.sd2df("work.manifest")
rows = []
for _, m in man.iterrows():
    real = SAS.sd2df(m["real"].strip())
    real.columns = [c.lower() for c in real.columns]
    if m["kind"].strip() == "work":
        syn = SAS.sd2df(m["syn"].strip())
    else:
        syn = pd.read_csv(m["syn"].strip())
    syn.columns = [c.lower() for c in syn.columns]
    S = syn[cols].to_numpy(float)
    R = real[cols].to_numpy(float)
    ratio = len(S) / len(R)
    k = min(5, len(R) - 1)
    row = dict(group=m["grp"].strip(), file=m["label"].strip(),
               real_defaulters=len(R), synthetic=len(S), ratio=round(ratio, 2))
    # 1. original units, tolerances of the original code
    rec, nlines = smote_reconstruction_attack(S, k=k, r=ratio, line_eps=1e-12)
    tp, prec, recl = calculate_scores(R, rec, atol=1e-6)
    row.update(lines_raw=nlines, reconstructed_raw=len(rec), true_pos_raw=tp,
               precision_raw=round(prec, 4), recall_raw=round(recl, 4))
    # 2. columns standardised with the synthetic file
    mu, sd = S.mean(axis=0), S.std(axis=0)
    sd[sd == 0] = 1.0
    rec, nlines = smote_reconstruction_attack((S - mu) / sd, k=k, r=ratio, line_eps=1e-9)
    tp, prec, recl = calculate_scores((R - mu) / sd, rec, atol=1e-6)
    row.update(lines_std=nlines, reconstructed_std=len(rec), true_pos_std=tp,
               precision_std=round(prec, 4), recall_std=round(recl, 4))
    rows.append(row)
    print(rows[-1])

res = pd.DataFrame(rows)
res.to_csv(outpath + "/smote_reconstruction.csv", index=False)
print(res.to_string())
endsubmit;
run;

cas mysess terminate;
