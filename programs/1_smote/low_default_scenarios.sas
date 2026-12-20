/*******************************************************************************
  Low-default scenarios and additional SMOTE seeds - German Credit
  Thesis: Synthetic by Design (A. Di Lenardo)

  Why
    The German Credit training set has 30% defaults, far more than a real
    low default portfolio. Here the defaults are removed step by step and
    replaced with synthetic ones, as in the Aldermore experiment (Section 2.1):
      - all 490 "good" records are kept;
      - 54, 26 or 10 "bad" records are kept, i.e. 10%, 5% and 2% of the
        training set, drawn at random five times for each level (the 15
        reduced files ld_<level>_r<draw>_real.csv are prepared once, with
        seed 1000*draw + kept defaults, and copied into &ldpath before
        running this program);
      - synthetic "bad" records bring the defaults back to 210.
    evaluate_bank_measures.sas then compares, on the same 300 real test
    records, a model trained on the reduced real data with models trained
    on the reduced real data plus synthetic defaults.

  Inputs in &ldpath
    ld_<level>_r<draw>_real.csv        reduced real training set (15 files)
  Outputs in &ldpath (one set of files per level and draw)
    ld_<level>_r<draw>_smote.csv       SMOTE "bad" records
    ld_<level>_r<draw>_tabulargan.csv  TABULARGAN "bad" records (draws 1-3)
  and, in &mainpath, smote_seed1.csv ... smote_seed10.csv: the ten SMOTE seeds of the
  main experiment, needed for the confidence intervals.

  SAS Data Maker (by hand, when access is available)
    For each ld_<level>_r<draw>_real.csv: upload it, train PrivBayes and MST
    with the chosen epsilon, generate 20,000 records (output row multiplier
    40 for 500 rows; about 400 "bad" records expected at 2%) and export
    them into &ldpath as
      ld_<level>_r<draw>_dm_privbayes_eps<e>.csv
      ld_<level>_r<draw>_dm_mst_eps<e>.csv
    (for example ld_p05_r2_dm_mst_eps1.csv). The evaluation keeps only the
    "bad" records it needs.

  Files that already exist are not generated again: delete them to rerun.

  How to run it (Background Submit, one job per level)
    1. write in gan_freq and gan_ae the configuration chosen in
       tabulargan_tuning.sas (frequency option and autoencoder epochs);
    2. test: submit ld_job_test.sas (10% level, first draw only) and check
       its log;
    3. submit ld_job_p10.sas, ld_job_p05.sas and ld_job_p02.sas: they run at
       the same time, each in its own SAS and CAS sessions. Only the p10 job
       also generates the ten SMOTE seeds of the main experiment. The test
       draw is not repeated.
  Running this program directly does all levels one after the other.
*******************************************************************************/

/* a setting is taken from here unless a job file has already set it */
%macro setdef(var, value);
  %global &var;
  %if %length(%superq(&var)) = 0 %then %let &var = &value;
%mend;

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath   = &root/data;
%let mainpath = &root/synthetic/full;              /* files of the main experiment */
%let ldpath   = &root/synthetic/low_default;   /* files of this program        */

/* scenario settings */
/* levels, labels, nreps and run_smote_main can be set by a job file
   (ld_job_*.sas), so that the three levels run at the same time            */
%setdef(levels, 54 26 10)       /* "bad" records kept: 10%, 5%, 2%        */
%setdef(labels, p10 p05 p02)    /* labels used in the file names          */
%setdef(nreps, 5)               /* random draws per level                 */
%setdef(run_smote_main, 1)      /* 1 = also the ten SMOTE seeds (one job only) */
%let target_bad = 210;          /* defaults restored with synthetic ones  */

/* TABULARGAN: slower, so only the first draws; use the configuration
   chosen in tabulargan_tuning.sas (epochs and freq)                      */
%setdef(run_gan, 1)             /* 0 = SMOTE only                          */
%setdef(reps, )                 /* draws to run, e.g. 3; empty = 1 to nreps */
%let gan_reps    = 3;
%let gan_epochs  = 300;
%let gan_freq    = default;     /* chosen in tabulargan_tuning.sas (step 1)  */
%let gan_ae      = 150;         /* autoencoder epochs, chosen after step 3 of tabulargan_tuning.sas */
%let gan_samples = 10000;       /* many records, so enough of them are "bad" */

/* the ten SMOTE seeds of the main experiment (1 to 10; existing files are kept) */
%let smote_seeds_from = 1;
%let smote_seeds_to   = 10;

options dlcreatedir;
libname _mk "&ldpath"; libname _mk clear;    /* creates the folder if missing */

cas mysess;
caslib _all_ assign;
libname mycas cas caslib=casuser;

%let interval = duration_months credit_amount age_years;
%let ordinal  = installment_rate_pct residence_since existing_credits num_dependents;
%let nominal  = checking_account credit_history purpose savings_account
                employment_since personal_status_sex other_debtors property
                other_installment_plans housing job telephone foreign_worker;

proc import datafile="&inpath/german_credit_train.csv" out=work.train
            dbms=csv replace; guessingrows=max; run;

data work.train_good work.train_bad;
  set work.train;
  if credit_risk = "bad" then output work.train_bad;
  else output work.train_good;
run;

/*---------------------------------------------------------------------------
  SMOTE on a CAS table of "bad" records (same settings as the main run)
---------------------------------------------------------------------------*/
/*---------------------------------------------------------------------------
  Helpers for TABULARGAN output
  - %nobs      number of rows of a SAS table
  - %csv_rows  number of data rows in a CSV (0 if missing or header only)
  - %finalize  brings the generated records into WORK (retrying if the CAS
               connection drops after a long training), keeps the requested
               records, rounds the integer variables, clips them to the range
               observed in the training data and exports the CSV. How many
               values fell outside the real range is written to a log CSV,
               because it is itself a result (TABULARGAN does not bound the
               values it generates).
---------------------------------------------------------------------------*/
%macro nobs(ds);
  %local id n;
  %let n = 0;
  %let id = %sysfunc(open(&ds));
  %if &id %then %do;
    %let n  = %sysfunc(attrn(&id, nlobs));
    %let id = %sysfunc(close(&id));
  %end;
  &n
%mend;

%macro csv_rows(file, mvar);
  %let &mvar = 0;
  %if %sysfunc(fileexist(&file)) %then %do;
    data _null_;
      infile "&file" end=eof;
      input;
      if eof then call symputx("&mvar", _n_ - 1);
    run;
  %end;
%mend;

%macro finalize(name=, casin=, ref=work.train, where=, keep=, outfile=, logdir=);
  %local try n castab lo1 hi1 lo2 hi2 lo3 hi3 oor1 oor2 oor3 oorrows;
  %let n = 0;
  %let oorrows = 0;

  /* 1. generated records into WORK */
  %if %length(&casin) %then %do;
    %let castab = %scan(&casin, 2, .);
    %do try = 1 %to 3;
      %if &n = 0 %then %do;
        options obs=max replace nosyntaxcheck;
        /* never reuse a table left by a previous run */
        proc datasets lib=work nolist nowarn; delete _gen; quit;
        data work._gen;
          set &casin;
          %if %length(&where) %then %do; where &where; %end;
        run;
        %if &syserr <= 4 %then %let n = %nobs(work._gen);
        %if &n = 0 and &try < 3 %then %do;
          %put WARNING: &name: attempt &try to read &casin failed, new attempt in 20 seconds.;
          options obs=max replace nosyntaxcheck;
          data _null_; rc = sleep(20, 1); run;
        %end;
      %end;
    %end;
    /* fallback: the CAS server writes the table to a CSV file itself, so the
       records are not lost when the CAS engine cannot read them back        */
    %if &n = 0 %then %do;
      %put WARNING: &name: reading through the CAS engine failed 3 times, CAS saves the table as &castab._raw.csv instead.;
      options obs=max replace nosyntaxcheck;
      proc datasets lib=work nolist nowarn; delete _gen; quit;
      proc casutil;
        save casdata="&castab" incaslib="casuser" outcaslib="casuser"
             casout="&castab._raw.csv" replace;
      quit;
      %if %sysfunc(fileexist(&caspath/&castab._raw.csv)) %then %do;
        proc import datafile="&caspath/&castab._raw.csv" out=work._gen
                    dbms=csv replace; guessingrows=max; run;
        %if %length(&where) %then %do;
          data work._gen; set work._gen; where &where; run;
        %end;
        %let n = %nobs(work._gen);
      %end;
      %else %put ERROR: &name: &caspath/&castab._raw.csv not found, check the folder of the CASUSER caslib.;
    %end;
  %end;
  %else %do;
    proc datasets lib=work nolist nowarn; delete _gen; quit;
    proc import datafile="&outfile" out=work._gen dbms=csv replace; guessingrows=max; run;
    %let n = %nobs(work._gen);
  %end;

  %if &n = 0 %then %do;
    %put ERROR: &name: no generated records could be read, nothing exported.;
    %return;
  %end;

  %if %length(&keep) %then %do;
    %if &n < &keep %then
      %put WARNING: &name: only &n records available out of &keep needed.;
    data work._gen; set work._gen(obs=&keep); run;
    %let n = %nobs(work._gen);
  %end;

  /* 2. range of the data the generator was trained on */
  proc sql noprint;
    select min(duration_months), max(duration_months),
           min(credit_amount),   max(credit_amount),
           min(age_years),       max(age_years)
      into :lo1 trimmed, :hi1 trimmed, :lo2 trimmed, :hi2 trimmed,
           :lo3 trimmed, :hi3 trimmed
      from &ref;
  quit;

  /* 3. round, count and clip */
  data work._gen;
    set work._gen end=_eof;
    array _v  duration_months credit_amount age_years;
    array _lo[3] _temporary_ (&lo1 &lo2 &lo3);
    array _hi[3] _temporary_ (&hi1 &hi2 &hi3);
    array _c[3]  _temporary_ (0 0 0);
    retain _rows 0;
    _flag = 0;
    do _i = 1 to 3;
      _v[_i] = round(_v[_i]);
      if _v[_i] < _lo[_i] or _v[_i] > _hi[_i] then do;
        _c[_i] = _c[_i] + 1;
        _flag = 1;
        _v[_i] = min(max(_v[_i], _lo[_i]), _hi[_i]);
      end;
    end;
    _rows = _rows + _flag;
    if _eof then do;
      call symputx('oor1', _c[1]);
      call symputx('oor2', _c[2]);
      call symputx('oor3', _c[3]);
      call symputx('oorrows', _rows);
    end;
    drop _i _flag _rows;
  run;

  %put NOTE: &name: &oorrows of &n records had values outside the real range (duration &oor1, amount &oor2, age &oor3), clipped.;

  /* 4. log: one small file per run (oor_<name>.csv, a single line), so that
        jobs running at the same time never write the same file;
        %combine_logs builds the summary table from these files             */
  %if %length(&casin) or &oorrows > 0 %then %do;
    data _null_;
      file "&logdir/oor_&name..csv" lrecl=1000;
      put "&name,&n,&oorrows,&oor1,&oor2,&oor3";
    run;
  %end;

  /* 5. export (an existing CSV is rewritten only if it changed) */
  %if %length(&casin) or &oorrows > 0 %then %do;
    proc export data=work._gen outfile="&outfile" dbms=csv replace; run;
  %end;
%mend;

/* summary table of the values out of range: one row per generated file, from
   the files oor_<name>.csv in &dir; rows of an older summary are kept for
   files that have no oor_ file of their own                                */
%macro combine_logs(dir=, out=);
  data work._oor_runs;
    length fname $256 fpath $512 line $300;
    keep line;
    rc  = filename('_oordir', "&dir");
    did = dopen('_oordir');
    if did > 0 then do;
      do i = 1 to dnum(did);
        fname = dread(did, i);
        if fname =: 'oor_' and lowcase(scan(fname, -1, '.')) = 'csv' then do;
          fpath = catx('/', "&dir", fname);
          infile _oorin filevar=fpath end=done truncover;
          do while (not done);
            input line $300.;
            if line ne '' then output;
          end;
        end;
      end;
      rc = dclose(did);
    end;
    rc = filename('_oordir');
    stop;
  run;
  data work._oor_old;
    length line $300;
    %if %sysfunc(fileexist(&out)) %then %do;
      infile "&out" truncover firstobs=2;
      input line $300.;
      if line = '' then delete;
    %end;
    %else %do;
      stop;
    %end;
  run;
  proc sql;
    create table work._oor_all as
      select line, scan(line, 1, ',') as name length=100 from work._oor_runs
      union all
      select line, scan(line, 1, ',') as name length=100 from work._oor_old
        where scan(line, 1, ',') not in
              (select scan(line, 1, ',') from work._oor_runs)
      order by name;
  quit;
  data _null_;
    file "&out" lrecl=1000;
    if _n_ = 1 then
      put "file,records,rows_out_of_range,duration_out,amount_out,age_out";
    set work._oor_all;
    _len = lengthn(line);
    put line $varying300. _len;
  run;
%mend;

%macro smote_cas(intable=, nsamples=, k=5, seed=, outcsv=);
  /* never export a table left by a previous call: after a long TABULARGAN
     training the job can lose the connection used to move tables between
     SAS and CAS, and a failed step would otherwise leave the old _sm      */
  proc datasets lib=work nolist nowarn; delete _sm; quit;
  proc casutil;
    droptable casdata="_smout" incaslib="casuser" quiet;
  quit;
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
      numSamples = &nsamples,
      k          = &k,
      seed       = &seed,
      casOut     = {name="_smout", caslib="casuser", replace=true};
  run;
  quit;

  %if not %sysfunc(exist(mycas._smout)) %then %do;
    %put ERROR: SMOTE produced no table for &outcsv, nothing exported.;
    %return;
  %end;
  data work._sm;
    set mycas._smout;
    length credit_risk $4;
    credit_risk = "bad";
    array ints duration_months credit_amount age_years &ordinal;
    do over ints; ints = round(ints); end;
  run;

  %if %sysfunc(exist(work._sm)) %then %do;
    %if %nobs(work._sm) = &nsamples %then %do;
      proc export data=work._sm outfile="&outcsv" dbms=csv replace; run;
    %end;
    %else %put ERROR: SMOTE table for &outcsv does not have &nsamples records, nothing exported.;
  %end;
%mend;

/*---------------------------------------------------------------------------
  1. One level and one draw
---------------------------------------------------------------------------*/
%macro one(nbad, lab, rep);
  %local name nsyn k ng;
  %let name = ld_&lab._r&rep;
  %let nsyn = %eval(&target_bad - &nbad);
  %let k    = %sysfunc(min(5, %eval(&nbad - 1)));

  options obs=max replace nosyntaxcheck;

  /* reduced real training set, prepared once outside SAS and saved in
     &ldpath as ld_<level>_r<draw>_real.csv: the same file is used by SMOTE,
     TABULARGAN and SAS Data Maker, so every generator sees the same data  */
  proc import datafile="&ldpath/&name._real.csv" out=work._real
              dbms=csv replace; guessingrows=max; run;
  data work._bad; set work._real; if credit_risk = "bad"; run;

  /* SMOTE: new defaults between the few real ones that are left */
  %if not %sysfunc(fileexist(&ldpath/&name._smote.csv)) %then %do;
    proc casutil; droptable casdata="b_&name" incaslib="casuser" quiet; quit;
    data mycas.b_&name; set work._bad; run;
    %smote_cas(intable=b_&name, nsamples=&nsyn, k=&k, seed=&rep,
               outcsv=&ldpath/&name._smote.csv);
  %end;

  /* TABULARGAN: trained on the whole reduced set, only its "bad" output is kept */
  %if &run_gan = 1 and &rep <= &gan_reps
      and ((&gan_freq ne orig and &gan_freq ne default) or %length(&gan_ae) = 0) %then
    %put ERROR: &name: write gan_freq (orig or default) and gan_ae (3 or 150) before running TABULARGAN, GAN skipped.;
  %else %if &run_gan = 1 and &rep <= &gan_reps %then %do;
    %local garows;
    %csv_rows(&ldpath/&name._tabulargan.csv, garows)
    %if &garows = 0 %then %do;
      proc casutil;
        droptable casdata="r_&name" incaslib="casuser" quiet;
        droptable casdata="g_&name" incaslib="casuser" quiet;
        droptable casdata="s_&name" incaslib="casuser" quiet;
      quit;
      data mycas.r_&name; set work._real; run;

      proc tabulargan data=mycas.r_&name seed=&rep numSamples=&gan_samples;
        input &interval                     / level=interval;
        input &ordinal &nominal credit_risk / level=nominal;
        gmm alpha=1 maxClusters=10 seed=&rep VB(maxVbIter=30);
        aeoptimization ADAM learningRate=0.0001 numEpochs=&gan_ae;
        ganoptimization ADAM(beta1=0.55 beta2=0.95) numEpochs=&gan_epochs;
        train embeddingDim=64 miniBatchSize=100
              %if &gan_freq = orig %then %do; useOrigLevelFreq %end; ;
        savestate rstore=mycas.s_&name;
        output out=mycas.g_&name;
      run;

      %if &syserr > 4 %then %do;
        %put ERROR: TABULARGAN failed for &name, nothing exported.;
      %end;
      %else %do;
        %finalize(name=&name._tabulargan, casin=mycas.g_&name, ref=work._real,
                  where=%str(credit_risk = "bad"), keep=&nsyn,
                  outfile=&ldpath/&name._tabulargan.csv,
                  logdir=&ldpath);
      %end;
    %end;
  %end;
%mend;

%macro run_levels;
  %local i j;
  %do i = 1 %to %sysfunc(countw(&levels));
    %if %length(&reps) %then %do;
      %do j = 1 %to %sysfunc(countw(&reps));
        %one(%scan(&levels, &i), %scan(&labels, &i), %scan(&reps, &j));
      %end;
    %end;
    %else %do;
      %do j = 1 %to &nreps;
        %one(%scan(&levels, &i), %scan(&labels, &i), &j);
      %end;
    %end;
  %end;
%mend;

/*---------------------------------------------------------------------------
  2. More SMOTE seeds for the main experiment (280 records each, as before)
---------------------------------------------------------------------------*/
%macro more_smote;
  %local s;
  proc casutil; droptable casdata="_allbad" incaslib="casuser" quiet; quit;
  data mycas._allbad; set work.train_bad; run;
  %do s = &smote_seeds_from %to &smote_seeds_to;
    %if not %sysfunc(fileexist(&mainpath/smote_seed&s..csv)) %then %do;
      %smote_cas(intable=_allbad, nsamples=280, k=5, seed=&s,
                 outcsv=&mainpath/smote_seed&s..csv);
    %end;
  %end;
%mend;

%run_levels;
%if &run_smote_main = 1 %then %do;
  %more_smote;
%end;
%combine_logs(dir=&ldpath, out=&ldpath/tabulargan_out_of_range.csv);

/* the next run in the same session starts again from the values above */
%symdel levels labels nreps run_smote_main run_gan reps / nowarn;

cas mysess terminate;
