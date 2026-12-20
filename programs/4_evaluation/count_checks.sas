/* Counts that are still computed outside SAS in Chapter 4 (shown in blue),
   now computed in SAS. Four parts, each writes one CSV in results:

   A. low_default_profile.csv        low default setting: for every file of draws 1-3
                            (real reduced set, SMOTE, TABULARGAN, PrivBayes,
                            MST), the share of defaulters and their profile:
                            share without a current account among defaulters,
                            mean duration of defaulters and of good borrowers
                            (Section 4.5.7, Table 4.12)
   B. smote_categories.csv   SMOTE, ten seeds of SAS Data and AI Studio and three
                            seeds of SAS Data Maker (column generator): total
                            variation distance of each
                            of the 13 categorical variables between synthetic
                            and real defaulters, and the same distance for
                            categories drawn with equal shares; medians of
                            duration, amount and age (Section 4.3.3)
   C. pilot_categories.csv   Data Maker pilots at epsilon 1: shares of the
                            categories of foreign worker, savings and purpose
                            (Section 4.5.4)
   D. tg_spearman.csv       TABULARGAN: Spearman correlation between duration
                            and default, real data and every run (Section 4.4.4)

   Files that do not exist are skipped with a warning. Run it normally;
   it takes a few seconds and needs no CAS session.                       */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let synpath = &root/synthetic/full;
%let ldpath  = &root/synthetic/low_default;

/* name of the file of the pilot with one parent and ten bins at epsilon 1:
   write it here if it is in &synpath, otherwise that pilot is skipped     */
%let pilot_p1b10 = dm_pilot_privbayes_p1_b10_eps1_seed1.csv;

%let nominal = checking_account credit_history purpose savings_account
               employment_since personal_status_sex other_debtors property
               other_installment_plans housing job telephone foreign_worker;

%macro _imp(path, out);
  proc import datafile="&path" out=&out dbms=csv replace; guessingrows=max; run;
%mend;

/*---------------------------------------------------------------------------
  A. Low default: share and profile of the defaulters
---------------------------------------------------------------------------*/
%macro prof(path=, level=, draw=, source=);
  %if not %sysfunc(fileexist(&path)) %then %do;
    %put WARNING: &path not found, skipped.;
    %return;
  %end;
  options obs=max replace nosyntaxcheck;
  %_imp(&path, work._f)
  proc sql;
    create table work._p as
    select "&level" as level length=4, &draw as draw, "&source" as source length=24,
           count(*) as n_records,
           sum(strip(credit_risk) = "bad") as n_bad,
           calculated n_bad / calculated n_records as share_bad,
           sum(strip(credit_risk) = "bad" and strip(checking_account) = "no_checking_account")
             / max(calculated n_bad, 1) as bad_share_no_checking,
           mean(case when strip(credit_risk) = "bad"  then duration_months end) as bad_mean_duration,
           mean(case when strip(credit_risk) = "good" then duration_months end) as good_mean_duration,
           mean(case when strip(checking_account) = "no_checking_account" then 1 else 0 end)
             as all_share_no_checking
    from work._f;
  quit;
  proc append base=work.ld_profilo data=work._p force; run;
%mend;

proc delete data=work.ld_profilo; run;
%macro part_a;
  %local l lab r m;
  %do l = 1 %to 3;
    %let lab = %scan(p10 p05 p02, &l);
    %do r = 1 %to 3;
      %prof(path=&ldpath/ld_&lab._r&r._real.csv,             level=&lab, draw=&r, source=real_reduced)
      %prof(path=&ldpath/ld_&lab._r&r._smote.csv,            level=&lab, draw=&r, source=smote)
      %prof(path=&ldpath/ld_&lab._r&r._tabulargan.csv,       level=&lab, draw=&r, source=tabulargan)
      %prof(path=&ldpath/ld_&lab._r&r._dm_privbayes_eps1.csv, level=&lab, draw=&r, source=dm_privbayes_eps1)
      %prof(path=&ldpath/ld_&lab._r&r._dm_mst_eps1.csv,      level=&lab, draw=&r, source=dm_mst_eps1)
    %end;
  %end;
%mend;
%part_a
proc export data=work.ld_profilo outfile="&root/results/low_default_profile.csv" dbms=csv replace; run;

/*---------------------------------------------------------------------------
  B. SMOTE: categorical variables against real defaulters and equal shares
---------------------------------------------------------------------------*/
options obs=max replace nosyntaxcheck;
%_imp(&root/data/german_credit_train.csv, work.train)
data work.train_bad; set work.train; where strip(credit_risk) = "bad"; run;

%macro tvd_one(syn=, seed=);
  %local i v;
  %do i = 1 %to %sysfunc(countw(&nominal, %str( )));
    %let v = %scan(&nominal, &i, %str( ));
    /* shares in the real defaulters, in the synthetic records, and the
       number of categories of the variable in the whole training set     */
    proc sql noprint;
      create table work._r as select strip(&v) as c length=60, count(*)/(select count(*) from work.train_bad) as pr
        from work.train_bad group by calculated c;
      create table work._s as select strip(&v) as c length=60, count(*)/(select count(*) from &syn) as ps
        from &syn group by calculated c;
      create table work._k as select distinct strip(&v) as c length=60 from work.train;
      select count(*) into :kcat trimmed from work._k;
      create table work._all as
        select coalesce(a.c, b.c, k.c) as c, coalesce(a.pr, 0) as pr, coalesce(b.ps, 0) as ps
        from work._r as a full join work._s as b on a.c = b.c
             full join work._k as k on coalesce(a.c, b.c) = k.c;
      create table work._t as
        select "&gen" as generator length=12, &seed as seed, "&v" as variable length=32,
               0.5 * sum(abs(ps - pr)) as tvd,
               0.5 * sum(abs(1/&kcat - pr)) as tvd_equal_shares
        from work._all;
    quit;
    proc append base=work.smote_cat data=work._t force; run;
  %end;
%mend;

proc delete data=work.smote_cat work.smote_med; run;
%let gen = sas;
%macro part_b;
  %local s;
  %do s = 1 %to 10;
    %if %sysfunc(fileexist(&synpath/smote_seed&s..csv)) %then %do;
      options obs=max replace nosyntaxcheck;
      %_imp(&synpath/smote_seed&s..csv, work._sm)
      %tvd_one(syn=work._sm, seed=&s)
      proc means data=work._sm noprint;
        var duration_months credit_amount age_years;
        output out=work._m(drop=_type_ _freq_) median= / autoname;
      run;
      data work._m; length generator $12; generator = "sas"; seed = &s; set work._m; run;
      proc append base=work.smote_med data=work._m force; run;
    %end;
    %else %put WARNING: smote_seed&s..csv not found, skipped.;
  %end;
  /* SMOTE of SAS Data Maker, seeds 1-3 (281 synthetic defaulters each) */
  %let gen = dm;
  %do s = 1 %to 3;
    %if %sysfunc(fileexist(&synpath/dm_smote_seed&s..csv)) %then %do;
      options obs=max replace nosyntaxcheck;
      %_imp(&synpath/dm_smote_seed&s..csv, work._sm)
      %tvd_one(syn=work._sm, seed=&s)
      proc means data=work._sm noprint;
        var duration_months credit_amount age_years;
        output out=work._m(drop=_type_ _freq_) median= / autoname;
      run;
      data work._m; length generator $12; generator = "dm"; seed = &s; set work._m; run;
      proc append base=work.smote_med data=work._m force; run;
    %end;
    %else %put WARNING: dm_smote_seed&s..csv not found, skipped.;
  %end;
  %let gen = sas;
  proc means data=work.train_bad noprint;
    var duration_months credit_amount age_years;
    output out=work._m(drop=_type_ _freq_) median= / autoname;
  run;
  data work._m; length generator $12; generator = "real"; seed = 0; set work._m; run;
  proc append base=work.smote_med data=work._m force; run;
%mend;
%part_b
proc export data=work.smote_cat outfile="&root/results/smote_categories.csv" dbms=csv replace; run;
proc export data=work.smote_med outfile="&root/results/smote_medians.csv"   dbms=csv replace; run;
title "B. SMOTE: mean TVD over the 13 categorical variables, synthetic and equal shares";
proc means data=work.smote_cat mean; var tvd tvd_equal_shares; run;
title;

/*---------------------------------------------------------------------------
  C. Data Maker pilots at epsilon 1: categories
---------------------------------------------------------------------------*/
proc delete data=work.pilot_cat; run;
%macro pil(file=, label=);
  %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
    %put WARNING: &file not found, skipped.;
    %return;
  %end;
  options obs=max replace nosyntaxcheck;
  %_imp(&synpath/&file, work._pl)
  %local v;
  %do i = 1 %to 3;
    %let v = %scan(foreign_worker savings_account purpose, &i);
    proc sql;
      create table work._q as
        select "&label" as source length=24, "&v" as variable length=32,
               strip(&v) as category length=60, count(*) / (select count(*) from work._pl) as share
        from work._pl group by calculated category;
    quit;
    proc append base=work.pilot_cat data=work._q force; run;
  %end;
%mend;
%pil(file=dm_privbayes_eps1_run1.csv, label=pilot_p3_b100)
%pil(file=&pilot_p1b10,              label=pilot_p1_b10)
/* real training data, for comparison */
data _null_; run;
%macro pil_real;
  %local v i;
  %do i = 1 %to 3;
    %let v = %scan(foreign_worker savings_account purpose, &i);
    proc sql;
      create table work._q as
        select "real" as source length=24, "&v" as variable length=32,
               strip(&v) as category length=60, count(*) / 700 as share
        from work.train group by calculated category;
    quit;
    proc append base=work.pilot_cat data=work._q force; run;
  %end;
%mend;
%pil_real
proc export data=work.pilot_cat outfile="&root/results/pilot_categories.csv" dbms=csv replace; run;

/*---------------------------------------------------------------------------
  D. TABULARGAN: Spearman correlation between duration and default
---------------------------------------------------------------------------*/
proc delete data=work.tg_sp; run;
%macro sp(path=, label=);
  %if not %sysfunc(fileexist(&path)) %then %do;
    %put WARNING: &path not found, skipped.;
    %return;
  %end;
  options obs=max replace nosyntaxcheck;
  %_imp(&path, work._g)
  data work._g; set work._g; bad = (strip(credit_risk) = "bad"); run;
  proc corr data=work._g spearman noprint outs=work._c; var duration_months credit_amount; with bad; run;
  data work._c; length source $40; set work._c; where _type_ = "CORR"; source = "&label"; keep source duration_months credit_amount; run;
  proc append base=work.tg_sp data=work._c force; run;
%mend;
%sp(path=&root/data/german_credit_train.csv,                         label=real)
%sp(path=&synpath/tabulargan_e300_orig_seed1.csv,               label=tg_ae3_logfreq_seed1)
%sp(path=&synpath/tabulargan_e300_default_seed1.csv,            label=tg_ae3_seed1)
%sp(path=&synpath/tabulargan_e300_ae150_default_seed1.csv,      label=tg_ae150_seed1)
%sp(path=&synpath/tabulargan_e300_ae150_default_seed2.csv,      label=tg_ae150_seed2)
%sp(path=&synpath/tabulargan_e300_ae150_default_seed3.csv,      label=tg_ae150_seed3)
proc export data=work.tg_sp outfile="&root/results/tg_spearman.csv" dbms=csv replace; run;
title "D. Spearman correlation of duration and amount with default";
proc print data=work.tg_sp noobs; run;
title;
