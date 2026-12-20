/*******************************************************************************
  ld_bootstrap_check.sas
  How precise are the gains of the low default setting? (Section 4.6.2)
  The AUCs of Table 4.15 are measured on 300 real test records, so a difference of
  one or two points may be chance. This program repeats part A of
  evaluate_bank_measures.sas on the same files and draws,
  with the logistic regression fitted by the penalised likelihood of Firth
  (maxiter 500, not affected by separation) and the same random forest, keeps the
  scores of every model on the test records, and computes a paired bootstrap of the
  test set (1,000 resamples, seed 2026): for each level, generator, draw and model,
  the 95% interval of the AUC gain over the reduced real data alone, and the interval
  of the mean gain over the draws (the same resamples are used for all draws).
  Draws in which the generator added no defaulter are left out.
  Outputs in &outpath:
    ld_bootstrap_auc.csv        AUCs of every fit (as low_default_results.csv)
    ld_bootstrap_draws.csv      gain and interval for each draw
    ld_bootstrap_levels.csv     mean gain over draws and its interval
  Reset the SAS session before running it. A little longer than part A.
*******************************************************************************/

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath  = &root/data;
%let synpath = &root/synthetic/full;
%let ldpath  = &root/synthetic/low_default;
%let outpath = &root/results;

%let nboot = 500;

/* low-default scenarios: labels and kept defaults must match
   low_default_scenarios.sas; add the Data Maker settings you generate      */
%let ld_labels  = p10 p05 p02;
%let ld_nbad    = 54 26 10;
%let ld_reps    = 5;
%let ld_methods = smote tabulargan dm_privbayes_eps1 dm_mst_eps1;

/* attribute inference */
%let sens   = savings_account;
%let qi_num = age_years residence_since num_dependents;
%let qi_cat = personal_status_sex job housing telephone foreign_worker;

cas mysess;
caslib _all_ assign;
libname mycas cas caslib=casuser;

%let interval = duration_months credit_amount age_years;
%let ordinal  = installment_rate_pct residence_since existing_credits num_dependents;
%let numvars  = &interval &ordinal;
%let nominal  = checking_account credit_history purpose savings_account
                employment_since personal_status_sex other_debtors property
                other_installment_plans housing job telephone foreign_worker;

/*---------------------------------------------------------------------------
  0. Real data (same samples as evaluate_synthetic_data.sas)
---------------------------------------------------------------------------*/
proc import datafile="&inpath/german_credit_train.csv" out=work.train
            dbms=csv replace; guessingrows=max; run;
proc import datafile="&inpath/german_credit_test.csv"  out=work.test
            dbms=csv replace; guessingrows=max; run;

/* identifier and 0/1 outcome on the test records */
data work.test; set work.test; tid = _n_; y = (credit_risk = "bad"); run;

data work.train_bad; set work.train; where credit_risk = "bad"; run;
data work.test_bad;  set work.test;  where credit_risk = "bad"; run;

proc surveyselect data=work.train     out=work.members     method=srs
                  sampsize=300 seed=2026 noprint; run;
proc surveyselect data=work.train_bad out=work.members_bad method=srs
                  sampsize=90  seed=2026 noprint; run;

/* accuracy of always guessing the most frequent savings class (baseline) */
proc sql noprint;
  select max(n) / sum(n) into :attr_base trimmed
  from (select &sens, count(*) as n from work.train group by &sens);
quit;

/*---------------------------------------------------------------------------
  Helper macros
---------------------------------------------------------------------------*/
%macro harmonize(ds);
  %local i v t;
  %let i = 1;
  %do %while(%scan(&numvars, &i) ne );
    %let v = %scan(&numvars, &i);
    %let t = ;
    proc sql noprint;
      select type into :t trimmed from dictionary.columns
      where libname = "WORK" and memname = %upcase("&ds") and upcase(name) = %upcase("&v");
    quit;
    %if &t = char %then %do;
      data work.&ds; set work.&ds(rename=(&v = _c)); &v = input(_c, best32.); drop _c; run;
    %end;
    %let i = %eval(&i + 1);
  %end;
%mend;

/* AUC (Mann-Whitney), ties count one half */
%macro auc(data, p, mvar);
  proc sql noprint;
    select sum(case when a.&p > b.&p then 1 when a.&p = b.&p then 0.5 else 0 end) / count(*)
      into :&mvar trimmed
    from &data(where=(credit_risk = "bad"  and &p ne .)) as a,
         &data(where=(credit_risk = "good" and &p ne .)) as b;
  quit;
%mend;

/* fits logistic regression and random forest on &trn and scores the 300
   real test records. Leaves work._lrsc (test records with P_bad) and, if
   est= is given, the logistic coefficients in that table.                 */
%macro fit(trn=, lrvar=, rfvar=, est=);
  /* lrvar and rfvar are the NAMES of the macro variables of the caller that
     receive the two AUCs. They must not be called lr or rf: a parameter
     with the same name as the variable it fills would hide it.          */
  %let &lrvar = .; %let &rfvar = .;
  /* scores left by the previous model must never be reused */
  proc delete data=work._lrsc work._rfsc; run;

  proc logistic data=&trn noprint %if %length(&est) %then outest=&est;;
    class &nominal / param=ref;
    model credit_risk(event="bad") = &numvars &nominal / firth maxiter=500;
    score data=work.test out=work._lrsc;
  run;
  %if %sysfunc(exist(work._lrsc)) %then %do;
    %auc(work._lrsc, P_bad, &lrvar);
  %end;

  proc casutil;
    droptable casdata="_trn"  incaslib="casuser" quiet;
    droptable casdata="_tst"  incaslib="casuser" quiet;
    droptable casdata="_rf"   incaslib="casuser" quiet;
    droptable casdata="_rfsc" incaslib="casuser" quiet;
  quit;
  data mycas._trn; set &trn; run;
  data mycas._tst; set work.test; run;

  proc forest data=mycas._trn ntrees=300 seed=12345;
    target credit_risk / level=nominal;
    input &numvars / level=interval;
    input &nominal / level=nominal;
    savestate rstore=mycas._rf;
  run;
  proc astore;
    score data=mycas._tst rstore=mycas._rf out=mycas._rfsc copyvars=(credit_risk tid y);
  run;
  data work._rfsc; set mycas._rfsc; p = P_credit_riskbad; run;
  %if %sysfunc(exist(work._rfsc)) %then %do;
    %auc(work._rfsc, p, &rfvar);
  %end;
  %else %put WARNING: random forest not scored (is the CAS session active?);

  /* keep the scores of both models on the test records, for the bootstrap */
  %if %symexist(g_method) %then %do;
    %if %sysfunc(exist(work._lrsc)) %then %do;
      data work._s1; length level $4 method $40 model $2;
        set work._lrsc(keep=tid y P_bad rename=(P_bad=p));
        level="&g_level"; draw=&g_draw; method="&g_method"; model="lr"; nadd=&g_nadd; run;
      proc append base=work.ld_scores data=work._s1 force; run;
    %end;
    %if %sysfunc(exist(work._rfsc)) %then %do;
      data work._s2; length level $4 method $40 model $2;
        set work._rfsc(keep=tid y p);
        level="&g_level"; draw=&g_draw; method="&g_method"; model="rf"; nadd=&g_nadd; run;
      proc append base=work.ld_scores data=work._s2 force; run;
    %end;
  %end;
%mend;

/*---------------------------------------------------------------------------
  A. Low-default scenarios
---------------------------------------------------------------------------*/
%macro ld_row(level, draw, nbad, method, nadded, lr, rf, lr0, rf0);
  /* a row that fails must not leave the previous one to be appended again */
  proc delete data=work._row; run;
  data work._row;
    length level $4 method $40;
    level = "&level"; draw = &draw; bad_kept = &nbad;
    bad_share_real = &nbad / (490 + &nbad);
    method = "&method"; synthetic_added = &nadded;
    AUC_logreg = &lr; AUC_rf = &rf;
    gain_logreg = AUC_logreg - &lr0;
    gain_rf     = AUC_rf     - &rf0;
  run;
  proc append base=work.ld_results data=work._row force; run;
%mend;

%macro ld_one(lab, rep, nbad);
  %local name nsyn i m f lr rf lr0 rf0 nadd;
  %let name = ld_&lab._r&rep;
  %let nsyn = %eval(210 - &nbad);
  %if not %sysfunc(fileexist(&ldpath/&name._real.csv)) %then %do;
    %put WARNING: &name._real.csv not found, skipped.;
    %return;
  %end;
  options obs=max replace nosyntaxcheck;

  proc import datafile="&ldpath/&name._real.csv" out=work._r dbms=csv replace;
    guessingrows=max; run;
  %harmonize(_r);

  %global g_level g_draw g_method g_nadd;
  %let g_level=&lab; %let g_draw=&rep; %let g_method=real_only; %let g_nadd=0;
  %fit(trn=work._r, lrvar=lr0, rfvar=rf0);
  %ld_row(&lab, &rep, &nbad, real_only, 0, &lr0, &rf0, &lr0, &rf0);

  %do i = 1 %to %sysfunc(countw(&ld_methods, %str( )));
    %let m = %scan(&ld_methods, &i, %str( ));
    %let f = &ldpath/&name._&m..csv;
    %if %sysfunc(fileexist(&f)) %then %do;
      proc import datafile="&f" out=work._s dbms=csv replace; guessingrows=max; run;
      %harmonize(_s);
      data work._s; set work._s; where credit_risk = "bad"; run;
      data work._aug; set work._r work._s(obs=&nsyn); run;
      proc sql noprint;
        select count(*) - (select count(*) from work._r) into :nadd trimmed from work._aug;
      quit;
      %let g_level=&lab; %let g_draw=&rep; %let g_method=&m; %let g_nadd=&nadd;
      %fit(trn=work._aug, lrvar=lr, rfvar=rf);
      %ld_row(&lab, &rep, &nbad, &m, &nadd, &lr, &rf, &lr0, &rf0);
    %end;
  %end;
%mend;

%macro part_a;
  %local i j lr0 rf0;
  proc delete data=work.ld_results work.ld_scores; run;
  ods select none;

  /* reference: the full training set, 30% defaults */
  %fit(trn=work.train, lrvar=lr0, rfvar=rf0);
  %ld_row(p30, 0, 210, real_only, 0, &lr0, &rf0, &lr0, &rf0);

  %do i = 1 %to %sysfunc(countw(&ld_labels));
    %do j = 1 %to &ld_reps;
      %ld_one(%scan(&ld_labels, &i), &j, %scan(&ld_nbad, &i));
    %end;
  %end;
  ods select all;

  proc means data=work.ld_results noprint nway;
    class level bad_share_real method;
    var AUC_logreg AUC_rf gain_logreg gain_rf;
    output out=work.ld_summary(drop=_type_ rename=(_freq_=draws))
           mean= std= / autoname;
  run;

  proc export data=work.ld_results outfile="&outpath/ld_bootstrap_auc.csv"
              dbms=csv replace; run;


%mend;

/*---------------------------------------------------------------------------
  E. Fairness of the logistic scorecard on the real test set
     (called inside %bank, after the model has scored work.test)
---------------------------------------------------------------------------*/
%macro fair(sv=);
  proc casutil; droptable casdata="_fair" incaslib="casuser" quiet; quit;
  data mycas._fair;
    set work._lrsc(keep=credit_risk P_good P_bad personal_status_sex age_years
                   where=(P_good ne .));
    length sex_group $6 age_group $5;
    if upcase(substr(personal_status_sex, 1, 6)) = "FEMALE" then sex_group = "female";
    else sex_group = "male";
    if      age_years <= 25 then age_group = "18-25";
    else if age_years <= 35 then age_group = "26-35";
    else if age_years <= 45 then age_group = "36-45";
    else if age_years <= 55 then age_group = "46-55";
    else                         age_group = "55+";
  run;
  proc delete data=work._bm work._gm; run;
  ods select BiasMetrics GroupMetrics;
  ods output BiasMetrics=work._bm GroupMetrics=work._gm;
  proc assessbias data=mycas._fair nbins=10;
    var P_good;
    target credit_risk / event="good" level=nominal;
    fitstat pvar=P_bad / pevent="bad";
    sensitiveVar &sv;
  run;
  ods select none;
  %if %sysfunc(exist(work._bm)) %then %do;
    data work._bm;
      length method $40 epsilon $10 file $80 sensitive $10;
      method = "&method"; epsilon = "&eps"; seed = &seed; file = "&file"; sensitive = "&sv";
      set work._bm;
    run;
    proc append base=work.fair_bias data=work._bm force; run;
  %end;
  %else %put WARNING: PROC ASSESSBIAS gave no BiasMetrics table for &file (&sv);
  %if %sysfunc(exist(work._gm)) %then %do;
    data work._gm;
      length method $40 epsilon $10 file $80 sensitive $10;
      method = "&method"; epsilon = "&eps"; seed = &seed; file = "&file"; sensitive = "&sv";
      set work._gm;
    run;
    proc append base=work.fair_groups data=work._gm force; run;
  %end;
%mend;

/*---------------------------------------------------------------------------
  B, C, D. One dataset of the main experiment
---------------------------------------------------------------------------*/
%macro bank(file=, method=, eps=-, seed=1, mode=full);
  %local lr rf sgn rho brier ece citl af am pf pm ci_lo ci_hi acc_m acc_h
         fref pmem phol;
  %let sgn=.; %let rho=.; %let brier=.; %let ece=.; %let citl=.;
  %let af=.; %let am=.; %let pf=.; %let pm=.; %let ci_lo=.; %let ci_hi=.;
  %let acc_m=.; %let acc_h=.;
  options obs=max replace nosyntaxcheck;

  %if %upcase(&file) ne REAL %then %do;
    %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
      %put WARNING: &synpath/&file not found, skipped.;
      %return;
    %end;
    %if not %sysfunc(exist(work._sc_real)) %then %do;
      %put ERROR: run the REAL reference first.;
      %return;
    %end;
  %end;

  /* --- load (as in evaluate_synthetic_data.sas) --- */
  %if %upcase(&file) = REAL %then %do;
    data work._syn; set work.train; run;
  %end;
  %else %do;
    proc import datafile="&synpath/&file" out=work._syn dbms=csv replace;
      guessingrows=max; run;
    %harmonize(_syn);
  %end;
  %if &mode = augment %then %do;
    %let fref = work.train_bad; %let pmem = work.members_bad; %let phol = work.test_bad;
    data work._trn; set work.train work._syn; run;
  %end;
  %else %do;
    %let fref = work.train;     %let pmem = work.members;     %let phol = work.test;
    data work._trn; set work._syn; run;
  %end;

  /* --- a training set with one class only cannot train a scorecard:
         skip the file, so that no value of the previous file is reused --- */
  %local nclass;
  proc sql noprint;
    select count(distinct strip(credit_risk)) into :nclass trimmed from work._trn;
  quit;
  %if &nclass < 2 %then %do;
    %put WARNING: &file has only one class of credit_risk in the training data, skipped.;
    %return;
  %end;

  ods select none;

  /* --- fit the two models, keep the logistic coefficients --- */
  %fit(trn=work._trn, lrvar=lr, rfvar=rf, est=work._est);

  /* --- B1. scorecard coefficients compared with the real model --- */
  proc transpose data=work._est(drop=_: Intercept) out=work._estl(rename=(col1=est));
  run;
  %if %upcase(&file) = REAL %then %do;
    data work._estl_real; set work._estl(keep=_name_ est); run;
    data work._sc_real;   set work._lrsc(keep=tid y P_bad rename=(P_bad=p_real)); run;
  %end;
  %else %do;
    proc sql;
      create table work._cmp as
      select a._name_, a.est as est_real, b.est as est_syn
      from work._estl_real as a inner join work._estl as b
        on a._name_ = b._name_
      where a.est is not missing and b.est is not missing;
    quit;
    proc iml;
      use work._cmp; read all var {est_real est_syn} into E; close work._cmp;
      if nrow(E) > 2 then do;
        same = (sign(E[,1]) = sign(E[,2]));
        R = corr(E, "Spearman");
        call symputx("sgn", same[:]);
        call symputx("rho", R[1,2]);
      end;
    quit;
  %end;

  /* --- B2. calibration of the predicted PDs --- */
  data work._c; set work._lrsc(keep=tid y P_bad personal_status_sex); where P_bad ne .; run;
  proc sql noprint;
    select mean((P_bad - y) ** 2), mean(P_bad) - mean(y)
      into :brier trimmed, :citl trimmed from work._c;
  quit;
  proc rank data=work._c groups=10 out=work._cr; var P_bad; ranks bin; run;
  proc sql noprint;
    create table work._cb as
      select bin, count(*) as n, mean(P_bad) as mean_pd, mean(y) as observed_rate
      from work._cr group by bin;
    select sum(n * abs(mean_pd - observed_rate)) / sum(n) into :ece trimmed from work._cb;
  quit;
  data work._cb;
    length method $40 epsilon $10;
    set work._cb; method = "&method"; epsilon = "&eps"; seed = &seed;
  run;
  proc append base=work.calib data=work._cb force; run;

  /* --- B3. women and men --- */
  data work._cf work._cm;
    set work._lrsc(where=(P_bad ne .));
    if upcase(substr(personal_status_sex, 1, 6)) = "FEMALE" then output work._cf;
    else output work._cm;
  run;
  %auc(work._cf, P_bad, af);
  %auc(work._cm, P_bad, am);
  proc sql noprint;
    select mean(P_bad) - mean(y) into :pf trimmed from work._cf;
    select mean(P_bad) - mean(y) into :pm trimmed from work._cm;
  quit;

  /* --- E. fairness with PROC ASSESSBIAS --- */
  %fair(sv=sex_group);
  %fair(sv=age_group);

  /* --- C. bootstrap interval for AUC(synthetic) - AUC(real) --- */
  %if %upcase(&file) ne REAL %then %do;
    proc sql;
      create table work._pair as
      select a.tid, a.y, a.p_real, b.P_bad as p_syn
      from work._sc_real as a inner join work._lrsc as b on a.tid = b.tid
      where a.p_real is not missing and b.P_bad is not missing;
    quit;
    proc surveyselect data=work._pair out=work._bs method=urs samprate=1
                      reps=&nboot outhits seed=4242 noprint; run;
    proc rank data=work._bs out=work._bsr ties=mean;
      by replicate; var p_real p_syn; ranks r_real r_syn;
    run;
    proc sql;
      create table work._bauc as
      select replicate,
             (sum(r_real * y) - sum(y) * (sum(y) + 1) / 2) / (sum(y) * (count(*) - sum(y))) as auc_real,
             (sum(r_syn  * y) - sum(y) * (sum(y) + 1) / 2) / (sum(y) * (count(*) - sum(y))) as auc_syn
      from work._bsr group by replicate;
    quit;
    data work._bauc; set work._bauc; d = auc_syn - auc_real; run;
    proc univariate data=work._bauc noprint;
      var d; output out=work._bci pctlpts=2.5 97.5 pctlpre=ci_;
    run;
    data _null_; set work._bci; call symputx("ci_lo", ci_2_5); call symputx("ci_hi", ci_97_5); run;
  %end;

  /* --- D. attribute inference --- */
  proc casutil;
    droptable casdata="_ai"    incaslib="casuser" quiet;
    droptable casdata="_airf"  incaslib="casuser" quiet;
    droptable casdata="_aimem" incaslib="casuser" quiet;
    droptable casdata="_aihol" incaslib="casuser" quiet;
    droptable casdata="_aims"  incaslib="casuser" quiet;
    droptable casdata="_aihs"  incaslib="casuser" quiet;
  quit;
  data mycas._ai;    set work._syn; run;
  data mycas._aimem; set &pmem;     run;
  data mycas._aihol; set &phol;     run;
  proc forest data=mycas._ai ntrees=200 seed=12345;
    target &sens / level=nominal;
    input &qi_num / level=interval;
    input &qi_cat / level=nominal;
    savestate rstore=mycas._airf;
  run;
  proc astore;
    score data=mycas._aimem rstore=mycas._airf out=mycas._aims copyvars=(&sens);
  run;
  proc astore;
    score data=mycas._aihol rstore=mycas._airf out=mycas._aihs copyvars=(&sens);
  run;
  data work._aims; set mycas._aims; run;
  data work._aihs; set mycas._aihs; run;
  proc sql noprint;
    select mean(strip(I_&sens) = strip(&sens)) into :acc_m trimmed from work._aims;
    select mean(strip(I_&sens) = strip(&sens)) into :acc_h trimmed from work._aihs;
  quit;

  ods select all;

  proc delete data=work._row; run;
  data work._row;
    length method $40 epsilon $10 file $80;
    method = "&method"; epsilon = "&eps"; seed = &seed; file = "&file";
    AUC_logreg = &lr; AUC_rf = &rf;
    coef_same_sign = &sgn; coef_spearman = &rho;
    brier = &brier; ece = &ece; calib_in_large = &citl;
    AUC_women = &af; AUC_men = &am; AUC_gap_men_women = AUC_men - AUC_women;
    pd_bias_women = &pf; pd_bias_men = &pm;
    AUC_diff_vs_real_lo95 = &ci_lo; AUC_diff_vs_real_hi95 = &ci_hi;
    attr_acc_members = &acc_m; attr_acc_nonmembers = &acc_h;
    attr_gap = attr_acc_members - attr_acc_nonmembers;
    attr_baseline = &attr_base;
  run;
  proc append base=work.bank_results data=work._row force; run;
  %put NOTE: advanced evaluation done for &method eps=&eps seed=&seed;
%mend;

/* datasets of the main experiment: missing files are skipped */
%macro part_bcd;
  %local s e d eps;
  proc delete data=work.bank_results work.calib work.fair_bias work.fair_groups; run;

  %bank(file=REAL, method=real_data, eps=-, seed=0, mode=full);

  %do s = 1 %to 10;
    %bank(file=smote_seed&s..csv, method=smote, seed=&s, mode=augment);
  %end;
  %do s = 1 %to 3;
    %bank(file=tabulargan_e300_orig_seed&s..csv,    method=tabulargan_e300_orig,    seed=&s);
    %bank(file=tabulargan_e300_default_seed&s..csv, method=tabulargan_e300_default, seed=&s);
    %bank(file=tabulargan_e300_ae150_default_seed&s..csv, method=tabulargan_e300_ae150_default, seed=&s);
  %end;
  %do s = 1 %to 10;
    %do e = 1 %to 3;
      %let eps = %scan(0.1 1 10, &e, %str( ));
      %bank(file=dm_privbayes_eps&eps._run&s..csv, method=dm_privbayes, eps=&eps, seed=&s);
      %bank(file=dm_mst_eps&eps._run&s..csv,       method=dm_mst,       eps=&eps, seed=&s);
    %end;
  %end;
  /* controls at epsilon = 10,000, the MST of dpmm, Private Evolution and
     SMOTE of Data Maker (files that do not exist yet are skipped)          */
  %bank(file=dm_diag_privbayes_eps10000_seed1.csv, method=dm_privbayes, eps=10000, seed=1);
  %bank(file=dm_diag_mst_eps10000_seed1.csv,       method=dm_mst,       eps=10000, seed=1);
  %bank(file=dpmm_mst_eps1_default_seed1.csv,      method=dpmm_mst,     eps=1,     seed=1);
  %bank(file=dpmm_mst_eps10000_default_seed1.csv,  method=dpmm_mst,     eps=10000, seed=1);
  %do e = 1 %to 3;
    %let eps = %scan(1 10 20, &e, %str( ));
    %bank(file=dm_pe_eps&eps._run1.csv, method=dm_pe, eps=&eps, seed=1);
  %end;
  %do s = 1 %to 3;
    %bank(file=dm_smote_seed&s..csv, method=dm_smote, seed=&s, mode=augment);
  %end;
  /* PrivBayes of dpmm with the settings of Budnyuk (2025) */
  %do e = 1 %to 3;
    %let eps = %scan(0.1 5 100, &e, %str( ));
    %do d = 1 %to 4;
      %bank(file=dpmm_privbayes_eps&eps._deg&d._seed1.csv, method=dpmm_privbayes_deg&d, eps=&eps, seed=1);
    %end;
  %end;

  proc means data=work.bank_results noprint nway;
    class method epsilon;
    var AUC_logreg coef_same_sign coef_spearman brier ece calib_in_large
        AUC_gap_men_women pd_bias_women pd_bias_men
        AUC_diff_vs_real_lo95 AUC_diff_vs_real_hi95
        attr_acc_members attr_acc_nonmembers attr_gap;
    output out=work.bank_summary(drop=_type_ rename=(_freq_=runs))
           mean= std= / autoname;
  run;

  proc export data=work.bank_results outfile="&outpath/bank_results.csv"
              dbms=csv replace; run;
  proc export data=work.bank_summary outfile="&outpath/bank_results_summary.csv"
              dbms=csv replace; run;
  proc export data=work.calib outfile="&outpath/calibration_deciles.csv"
              dbms=csv replace; run;
  %if %sysfunc(exist(work.fair_bias)) %then %do;
    proc export data=work.fair_bias outfile="&outpath/fairness_bias_metrics.csv"
                dbms=csv replace; run;
  %end;
  %if %sysfunc(exist(work.fair_groups)) %then %do;
    proc export data=work.fair_groups outfile="&outpath/fairness_group_metrics.csv"
                dbms=csv replace; run;
  %end;
%mend;

/*---------------------------------------------------------------------------
  Privacy-utility frontier, from the summary of the main evaluation
---------------------------------------------------------------------------*/
%macro frontier;
  %if not %sysfunc(fileexist(&outpath/results_summary.csv)) %then %do;
    %put WARNING: run evaluate_synthetic_data.sas first (results_summary.csv missing).;
    %return;
  %end;
  proc import datafile="&outpath/results_summary.csv" out=work.sint dbms=csv replace;
    guessingrows=max; run;
  ods listing gpath="&outpath";
  ods graphics / reset imagename="frontiera_privacy_utilita" imagefmt=png width=16cm height=11cm;
  proc sgplot data=work.sint;
    scatter x=MIA_AUC_Mean y=AUC_logreg_Mean / group=method datalabel=epsilon
            markerattrs=(size=10);
    refline 0.5 / axis=x lineattrs=(pattern=dash);
    xaxis label="Membership inference AUC (0.5 = the attacker is guessing)";
    yaxis label="TSTR AUC, logistic regression";
  run;
  ods graphics off;
%mend;

%part_a;

/* paired bootstrap of the test set */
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
sc = SAS.sd2df("work.ld_scores")
for c in ["level", "method", "model"]:
    sc[c] = sc[c].astype(str).str.strip()
d, l = paired_bootstrap(sc, B=1000, seed=2026, n_test=300)
d.to_csv(outpath + "/ld_bootstrap_draws.csv", index=False)
l.to_csv(outpath + "/ld_bootstrap_levels.csv", index=False)
print(l.to_string())
endsubmit;
run;

cas mysess terminate;
