/*******************************************************************************
  TABULARGAN, second series - German Credit
  Thesis: Synthetic by Design (A. Di Lenardo)

  Why: in the first series (50 GAN epochs) the discriminator loss was still
  falling at the last epoch, the share of "bad" records rose from 0.30 to
  0.49 and the AUC varied a lot between seeds. Two changes are tested:
    - 300 GAN epochs instead of 50 (with 700 rows and mini-batches of 100,
      50 epochs are only about 350 updates of the networks);
    - with and without the useOrigLevelFreq option, which controls how the
      categories are sampled during training. After each run, check the
      line "Whether to Use Log Frequency of Categorical Levels in the
      Conditional Sampling" in the Model Information table: it shows what
      the option does in your release.
  Everything else is unchanged, so the comparison with the first series is
  fair.

  How to run it
    STEP 1  seed 1 for both configurations (tg_step = 1). Then run
            evaluate_synthetic_data.sas and choose the configuration ONLY
            on the measures computed on the training data (bad_share closest
            to 0.30, lower TVD, JSD, spearman_diff and cramersV_diff). The AUC
            must not be used for the choice, because it is computed on the
            test set.
    STEP 3  (test, run before step 2) seed 1 of default with the autoencoder
            trained for 150 epochs instead of 3 (tg_step = 3). The value 3
            came from Example 40.1 of the documentation, which uses small
            values "for brevity"; the documentation recommends more than
            100 epochs (SAS Viya: Machine Learning Procedures 2026.11,
            pp. 1123, 1139). Output: tabulargan_e300_ae150_default_seed1.csv.
            Compare it with tabulargan_e300_default_seed1.csv on the
            training measures and write 3 or 150 in chosen_ae.
    STEP 2  set tg_step to 2 (chosen_freq = default, chosen_ae as decided).
            Seeds 2 and 3 can be trained one after the other by running this
            program, or at the same time by submitting
            tabulargan_job_seed2.sas and tabulargan_job_seed3.sas with
            Background Submit: each job opens its own SAS and CAS sessions,
            runs this program for its own seed and writes its own files.
            Then run the evaluation once more.
    Apart from the autoencoder epochs of step 3, all the other settings
    stay as in step 1, so that the runs can be compared.

  Outputs in &outpath: tabulargan_e300_orig_seed1.csv,
  tabulargan_e300_default_seed1.csv, ... and tabulargan_out_of_range.csv,
  which records how many generated values fell outside the range of the
  training data (rebuilt at the end of every run from the one-line files
  oor_<name>.csv, one per generated file). TABULARGAN does not bound what it generates (negative
  amounts, ages below 20 were found in the first run): such values are
  clipped to the observed minimum and maximum before export, and their
  number is kept as a result. Each training takes about 45 minutes in
  SAS Data and AI Studio 2026.09: if the connection to CAS drops when the
  records are read back, the read is retried, and a header-only CSV is
  treated as missing so the run is repeated.
*******************************************************************************/

/* a setting is taken from here unless a job file has already set it */
%macro setdef(var, value);
  %global &var;
  %if %length(%superq(&var)) = 0 %then %let &var = &value;
%mend;

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath  = &root/data;
%let outpath = &root/synthetic/full;

cas mysess;
caslib _all_ assign;
libname mycas cas caslib=casuser;

proc import datafile="&inpath/german_credit_train.csv" out=work.train
            dbms=csv replace; guessingrows=max; run;
data mycas.train; set work.train; run;

%let interval = duration_months credit_amount age_years;
%let ordinal  = installment_rate_pct residence_since existing_credits num_dependents;
%let nominal  = checking_account credit_history purpose savings_account
                employment_since personal_status_sex other_debtors property
                other_installment_plans housing job telephone foreign_worker;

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

/* freq=orig    -> TRAIN statement with useOrigLevelFreq (as in the first series)
   freq=default -> TRAIN statement without the option                        */
/* ae = epochs of the autoencoder. 3 is the value of Example 40.1 of the
   documentation, where "small option values are used for brevity"; the
   documentation recommends more than 100 epochs and the default is 150
   (SAS Viya: Machine Learning Procedures 2026.11, pp. 1123, 1128, 1139).
   Runs with ae=3 keep the names of step 1; other values add _ae<n>.       */
%macro run_gan(seed=, epochs=300, freq=orig, ae=3);
  %local name store outtab rows;
  %if &ae = 3 %then %do;
    %let name  = tabulargan_e&epochs._&freq._seed&seed;
    %let store = gs_e&epochs._&freq._s&seed;
  %end;
  %else %do;
    %let name  = tabulargan_e&epochs._ae&ae._&freq._seed&seed;
    %let store = gs_e&epochs._a&ae._&freq._s&seed;
  %end;
  /* SAS table names can be at most 32 characters: short CAS names for the
     model and for the generated rows; the CSV keeps the long name          */
  %let outtab = g_%substr(&store, 4);

  options obs=max replace nosyntaxcheck;

  /* runs already done are not repeated; an empty CSV (header only) is
     treated as missing, so a failed export is run again                    */
  %csv_rows(&outpath/&name..csv, rows)
  %if &rows > 0 %then %do;
    %put NOTE: &outpath/&name..csv already exists, training skipped.;
    /* files exported before the range check are checked and clipped now */
    %finalize(name=&name, outfile=&outpath/&name..csv,
              logdir=&outpath);
    %return;
  %end;

  proc tabulargan data=mycas.train seed=&seed numSamples=700;
    input &interval                         / level=interval;
    input &ordinal &nominal credit_risk     / level=nominal;
    gmm alpha=1 maxClusters=10 seed=&seed VB(maxVbIter=30);
    aeoptimization ADAM learningRate=0.0001 numEpochs=&ae;
    ganoptimization ADAM(beta1=0.55 beta2=0.95) numEpochs=&epochs;
    train embeddingDim=64 miniBatchSize=100
          %if &freq = orig %then %do; useOrigLevelFreq %end; ;
    savestate rstore=mycas.&store;
    output out=mycas.&outtab;
  run;

  /* if training failed, nothing is exported */
  %if &syserr > 4 %then %do;
    %put ERROR: TABULARGAN failed for &name, nothing exported.;
    %return;
  %end;

  %finalize(name=&name, casin=mycas.&outtab, outfile=&outpath/&name..csv,
            logdir=&outpath);
%mend;

/*---------------------------------------------------------------------------
  What this run does
---------------------------------------------------------------------------*/
%setdef(tg_step, 2)         /* 1 = seed 1 of orig and default (done)
                               2 = seeds of the chosen configuration
                               3 = test: seed 1, default, autoencoder 150 epochs (done) */
%let chosen_freq = default; /* chosen after step 1 on the training measures   */
%setdef(chosen_ae, 150)     /* autoencoder epochs for step 2: 150, chosen after
                               the test of step 3 (14 Dec 2026)                 */
%setdef(tg_seeds, 2 3)      /* seeds of step 2; a job file sets only its own  */

%macro run_step;
  %local i;
  %if &tg_step = 1 %then %do;
    %run_gan(seed=1, epochs=300, freq=orig);
    %run_gan(seed=1, epochs=300, freq=default);
  %end;
  %else %if &tg_step = 3 %then %do;
    %run_gan(seed=1, epochs=300, freq=default, ae=150);
  %end;
  %else %if &chosen_freq ne orig and &chosen_freq ne default %then %do;
    %put ERROR: write orig or default in chosen_freq (tabulargan_tuning.sas) before step 2, nothing trained.;
  %end;
  %else %do;
    %do i = 1 %to %sysfunc(countw(&tg_seeds));
      %run_gan(seed=%scan(&tg_seeds, &i), epochs=300, freq=&chosen_freq, ae=&chosen_ae);
    %end;
  %end;
  %combine_logs(dir=&outpath, out=&outpath/tabulargan_out_of_range.csv);
%mend;
%run_step;

/* the next run in the same session starts again from the values above */
%symdel tg_seeds tg_step chosen_ae / nowarn;

cas mysess terminate;
