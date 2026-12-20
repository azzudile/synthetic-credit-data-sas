/*******************************************************************************
  audit_step_check.sas

  Runs the SAS Studio custom step "SDG - Audit Synthetic Data Utility" on the
  synthetic files of the thesis, as an external check of the evaluation
  program (evaluate_synthetic_data.sas).

  Source of the step: sassoftware/sas-studio-custom-steps, folder
  "SDG - Audit Synthetic Data Utility", version 1.1 (01JUL2026), author
  Alina Budnyuk, commit 6370b14 (25 Nov 2026), Apache License 2.0.
  Section 2 below is the macro %syntheticDataComparison copied from the file
  extras/SDG - Audit Synthetic Data Utility.sas without any change. The lines
  of that file that call the macro with the values of the step interface and
  then delete it are not copied, so that the macro can be called in a loop.

  What the step measures (from its code):
    - numeric columns: mean, median and standard deviation, one by one;
    - character columns: total variation distance and Jensen-Shannon
      distance of the category shares;
    - pairs of character columns: Cramer's V of PROC FREQ (no bias
      correction; signed for 2x2 tables);
    - pairs of numeric columns: Spearman correlation.
  Pairs made of one numeric and one character column are not measured.
  Column types are taken from the real table.

  Real reference: the training set (700 records). For SMOTE files, which
  hold only synthetic defaulters, both tables are restricted to
  credit_risk = "bad" through the filterCondition option of the step.
  Baseline: the test set (300 real records) compared with the training set,
  on all records and on defaulters only.

  Files with other columns than the training set (the MST diagnostic runs
  without numeric variables, with six columns or all as text) are not
  included, because the step takes the columns from the real table.

  Outputs in &outpath (one row per file, or per file and pair):
    audit_step_scores.csv         summary scores of the step
    audit_step_cat_pairs.csv      Cramer's V per pair of character columns
    audit_step_num_pairs.csv      Spearman correlation per pair of numeric columns
    audit_step_cat_univariate.csv TVD and JSD per character column
    audit_step_num_univariate.csv mean, median, std per numeric column
*******************************************************************************/

/*---------------------------------------------------------------------------
  1. Paths and variables (same as evaluate_synthetic_data.sas)
---------------------------------------------------------------------------*/
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath  = &root/data;
%let synpath = &root/synthetic/full;
%let outpath = &root/results;

%let interval = duration_months credit_amount age_years;
%let ordinal  = installment_rate_pct residence_since existing_credits num_dependents;
%let numvars  = &interval &ordinal;

options obs=max replace nosyntaxcheck;

proc import datafile="&inpath/german_credit_train.csv" out=work.train
            dbms=csv replace; guessingrows=max; run;
proc import datafile="&inpath/german_credit_test.csv"  out=work.test
            dbms=csv replace; guessingrows=max; run;

/* numeric columns read as text are converted back to numbers
   (same macro as in evaluate_synthetic_data.sas) */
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

/*---------------------------------------------------------------------------
  2. Macro of the custom step, copied without changes
---------------------------------------------------------------------------*/
%macro syntheticDataComparison(
    realTable       = ,
    synthTable      = ,
    filterCondition = ,
    outLib          = WORK,
    summary         = ,
    tablePrefix     = ,
    extraTables     = 1
);

    /* ============================================================
       0.  SETUP
       ============================================================ */
    %local wc char_vars num_vars nChar nNum i var prefix
           sc_numUni sc_catUni sc_catRel sc_numRel
           tbl_summary tbl_numUni tbl_catUni tbl_catRel tbl_numRel
           writeDetails _sumLib _sumName _sumVal;

    options nosyntaxcheck;

    /* --- reusable WHERE-clause dataset option --- */
    %if %length(&filterCondition.) > 0 %then
        %let wc = (where=(&filterCondition.));
    %else
        %let wc = ;

    /* --- optional prefix --- */
    %if %length(&tablePrefix.) > 0 %then
        %let prefix = &tablePrefix._;
    %else
        %let prefix = ;

    /* --- summary table: ignore SAS Studio's auto-generated placeholder
           names (containing "_FLW") so the default applies --- */
    %let _sumVal = &summary.;
    %if %index(%upcase(&_sumVal.), _FLW) > 0 %then
        %let _sumVal = ;

    %if %length(&_sumVal.) = 0 %then %do;
        %let _sumLib  = &outLib.;
        %let _sumName = similarity_scores;
    %end;
    %else %if %index(&_sumVal., .) > 0 %then %do;
        %let _sumLib  = %scan(&_sumVal., 1, .);
        %let _sumName = %scan(&_sumVal., 2, .);
    %end;
    %else %do;
        %let _sumLib  = &outLib.;
        %let _sumName = &_sumVal.;
    %end;
    %let tbl_summary = &_sumLib..&prefix.&_sumName.;

    /* --- detail tables always use the standard name in outLib + prefix --- */
    %let tbl_numUni = &outLib..&prefix.detail_num_univariate;
    %let tbl_catUni = &outLib..&prefix.detail_cat_univariate;
    %let tbl_catRel = &outLib..&prefix.detail_cat_relationship;
    %let tbl_numRel = &outLib..&prefix.detail_num_relationship;

    /* --- decide whether to keep the detail tables after the run --- */
    %let writeDetails = 0;
    %if %symexist(extraTables) %then %do;
        %if &extraTables. = 1 %then %let writeDetails = 1;
    %end;
    %else %do;
        %let writeDetails = 1;
    %end;

    /* --- discover character variables --- */
    proc sql noprint;
        select name into :char_vars separated by ' '
        from dictionary.columns
        where libname = upcase(scan("&realTable.", 1, '.'))
          and memname = upcase(scan("&realTable.", 2, '.'))
          and type    = 'char';
    quit;
    %let nChar = %sysfunc(countw(&char_vars.));

    /* --- discover numeric variables --- */
    proc sql noprint;
        select name into :num_vars separated by ' '
        from dictionary.columns
        where libname = upcase(scan("&realTable.", 1, '.'))
          and memname = upcase(scan("&realTable.", 2, '.'))
          and type    = 'num';
    quit;
    %let nNum = %sysfunc(countw(&num_vars.));

    /* initialise component scores to missing */
    %let sc_numUni = .;
    %let sc_catUni = .;
    %let sc_catRel = .;
    %let sc_numRel = .;


    /* ============================================================
       1.  NUMERIC UNIVARIATE SIMILARITY
       ============================================================ */
    %if &nNum. > 0 %then %do;

        proc means data=&realTable.&wc. noprint;
            var &num_vars.;
            output out=_nv_real mean= median= std= / autoname;
        run;

        proc means data=&synthTable.&wc. noprint;
            var &num_vars.;
            output out=_nv_fake mean= median= std= / autoname;
        run;

        proc transpose data=_nv_real(drop=_TYPE_ _FREQ_)
             out=_nv_real_t(rename=(_NAME_=statistic col1=real_value));
        run;
        proc transpose data=_nv_fake(drop=_TYPE_ _FREQ_)
             out=_nv_fake_t(rename=(_NAME_=statistic col1=fake_value));
        run;

        proc sort data=_nv_real_t; by statistic; run;
        proc sort data=_nv_fake_t; by statistic; run;

        data &tbl_numUni;
            merge _nv_real_t _nv_fake_t;
            by statistic;

            length variable $32 stat_type $10;
            stat_type = scan(statistic, -1, '_');
            variable  = substr(statistic, 1,
                          length(statistic) - length(stat_type) - 1);

            denom          = max(abs(real_value), abs(fake_value), 1);
            pct_similarity = 100 - 100 * abs(real_value - fake_value) / denom;

            drop denom;
        run;

        proc means data=&tbl_numUni noprint;
            var pct_similarity;
            output out=_nv_agg mean=_mean;
        run;

        data _null_;
            set _nv_agg;
            call symputx('sc_numUni', _mean / 100);
        run;

    %end;


    /* ============================================================
       2.  CATEGORICAL UNIVARIATE SIMILARITY
       ============================================================ */
    %if &nChar. > 0 %then %do;

        %do i = 1 %to &nChar.;
            %let var = %scan(&char_vars., &i.);

            proc freq data=&realTable.&wc. noprint;
                tables &var. / out=_cf_r_&i.;
            run;

            data _cf_r_&i.(keep=varname category PERCENT);
                length varname $32 category $256;
                set _cf_r_&i.;
                varname  = "&var.";
                category = strip(&var.);
            run;
        %end;

        data _cf_real;
            set %do i = 1 %to &nChar.; _cf_r_&i. %end;;
        run;

        %do i = 1 %to &nChar.;
            %let var = %scan(&char_vars., &i.);

            proc freq data=&synthTable.&wc. noprint;
                tables &var. / out=_cf_s_&i.;
            run;

            data _cf_s_&i.(keep=varname category PERCENT);
                length varname $32 category $256;
                set _cf_s_&i.;
                varname  = "&var.";
                category = strip(&var.);
            run;
        %end;

        data _cf_fake;
            set %do i = 1 %to &nChar.; _cf_s_&i. %end;;
        run;

        proc sort data=_cf_real; by varname category; run;
        proc sort data=_cf_fake; by varname category; run;

        data _cf_merged;
            merge _cf_real(rename=(PERCENT=real_pct))
                  _cf_fake(rename=(PERCENT=fake_pct));
            by varname category;

            real_p = coalesce(real_pct, 0) / 100;
            fake_p = coalesce(fake_pct, 0) / 100;

            tvd_i = abs(real_p - fake_p);

            M = (real_p + fake_p) / 2;

            if real_p > 0 and M > 0 then kl_r = real_p * log2(real_p / M);
            else kl_r = 0;

            if fake_p > 0 and M > 0 then kl_f = fake_p * log2(fake_p / M);
            else kl_f = 0;
        run;

        proc means data=_cf_merged noprint;
            by varname;
            var tvd_i kl_r kl_f;
            output out=_cf_summary
                sum(tvd_i) = tvd_raw
                sum(kl_r)  = kl_real
                sum(kl_f)  = kl_fake;
        run;

        data &tbl_catUni(keep=varname TVD JSD);
            set _cf_summary;
            JSD = sqrt(0.5 * (kl_real + kl_fake));
            TVD = 0.5 * tvd_raw;
        run;

        proc means data=&tbl_catUni mean max noprint;
            var TVD JSD;
            output out=_cf_agg
                mean = Mean_TVD Mean_JSD
                max  = Max_TVD  Max_JSD;
        run;

        data _null_;
            set _cf_agg;
            _tvd = mean((1 - Mean_TVD), (1 - Max_TVD));
            _jsd = mean((1 - Mean_JSD), (1 - Max_JSD));
            call symputx('sc_catUni', mean(_tvd, _jsd));
        run;

    %end;


    /* ============================================================
       3.  CATEGORICAL RELATIONSHIP FIDELITY (Cramér's V)
       ============================================================ */
    %if &nChar. >= 2 %then %do;

        ods exclude all;
        proc freq data=&realTable.&wc.;
            tables (&char_vars.) * (&char_vars.) / chisq;
            ods output ChiSq = _cv_real_chi;
        run;
        ods exclude none;

        data _cv_real(keep=Var1 Var2 Real_V);
            length Var1 Var2 $32;
            set _cv_real_chi(where=(statistic = "Cramer's V"));
            Var1   = scan(table, 2, ' ');
            Var2   = scan(table, 4, ' ');
            Real_V = value;
            if Var1 < Var2;
        run;

        ods exclude all;
        proc freq data=&synthTable.&wc.;
            tables (&char_vars.) * (&char_vars.) / chisq;
            ods output ChiSq = _cv_fake_chi;
        run;
        ods exclude none;

        data _cv_fake(keep=Var1 Var2 Fake_V);
            length Var1 Var2 $32;
            set _cv_fake_chi(where=(statistic = "Cramer's V"));
            Var1   = scan(table, 2, ' ');
            Var2   = scan(table, 4, ' ');
            Fake_V = value;
            if Var1 < Var2;
        run;

        proc sort data=_cv_real; by Var1 Var2; run;
        proc sort data=_cv_fake; by Var1 Var2; run;

        data &tbl_catRel;
            merge _cv_real _cv_fake;
            by Var1 Var2;
            if Real_V = . then Real_V = 0;
            if Fake_V = . then Fake_V = 0;
            Abs_Delta = abs(Real_V - Fake_V);
        run;

        proc means data=&tbl_catRel noprint;
            var Abs_Delta;
            output out=_cv_agg mean=_mean;
        run;

        data _null_;
            set _cv_agg;
            call symputx('sc_catRel', 1 - _mean);
        run;

    %end;


    /* ============================================================
       4.  NUMERIC RELATIONSHIP FIDELITY (Spearman)
       ============================================================ */
    %if &nNum. >= 2 %then %do;

        proc corr data=&realTable.&wc. spearman noprint outp=_sp_real;
            var &num_vars.;
        run;
        proc corr data=&synthTable.&wc. spearman noprint outp=_sp_fake;
            var &num_vars.;
        run;

        data _sp_real_long(keep=Var1 Var2 Real_Corr);
            set _sp_real(where=(_TYPE_ = 'CORR'));
            array v {*} &num_vars.;
            length Var1 Var2 $32;
            Var1 = _NAME_;
            do _j = 1 to dim(v);
                Var2      = vname(v[_j]);
                Real_Corr = v[_j];
                if Var1 < Var2 then output;
            end;
        run;

        data _sp_fake_long(keep=Var1 Var2 Fake_Corr);
            set _sp_fake(where=(_TYPE_ = 'CORR'));
            array v {*} &num_vars.;
            length Var1 Var2 $32;
            Var1 = _NAME_;
            do _j = 1 to dim(v);
                Var2      = vname(v[_j]);
                Fake_Corr = v[_j];
                if Var1 < Var2 then output;
            end;
        run;

        proc sort data=_sp_real_long; by Var1 Var2; run;
        proc sort data=_sp_fake_long; by Var1 Var2; run;

        data &tbl_numRel;
            merge _sp_real_long _sp_fake_long;
            by Var1 Var2;
            if Real_Corr = . then Real_Corr = 0;
            if Fake_Corr = . then Fake_Corr = 0;
            Abs_Delta = min(abs(Real_Corr - Fake_Corr), 1.0);
        run;

        proc means data=&tbl_numRel noprint;
            var Abs_Delta;
            output out=_sp_agg mean=_mean;
        run;

        data _null_;
            set _sp_agg;
            call symputx('sc_numRel', 1 - _mean);
        run;

    %end;


    /* ============================================================
       5.  FINAL SIMILARITY SCORES
       ============================================================ */
    data &tbl_summary;
        format overall_similarity_pct
               statistical_similarity_pct
               relational_similarity_pct
               num_similarity_pct
               char_similarity_pct
               char_corr_pct
               num_corr_pct percent10.3;

        num_similarity_pct  = &sc_numUni.;
        char_similarity_pct = &sc_catUni.;
        char_corr_pct       = &sc_catRel.;
        num_corr_pct        = &sc_numRel.;

        _nw = ifn(num_similarity_pct  = ., 0, &nNum.);
        _cw = ifn(char_similarity_pct = ., 0, &nChar.);

        if (_nw + _cw) > 0 then
            statistical_similarity_pct =
                (_nw * num_similarity_pct + _cw * char_similarity_pct)
                / (_nw + _cw);
        else
            statistical_similarity_pct = .;

        _nw_r = ifn(num_corr_pct  = ., 0, &nNum.);
        _cw_r = ifn(char_corr_pct = ., 0, &nChar.);

        if (_nw_r + _cw_r) > 0 then
            relational_similarity_pct =
                (_nw_r * num_corr_pct + _cw_r * char_corr_pct)
                / (_nw_r + _cw_r);
        else
            relational_similarity_pct = .;

        overall_similarity_pct = mean(
            statistical_similarity_pct,
            relational_similarity_pct
        );

        drop _nw _cw _nw_r _cw_r;
    run;


    /* ============================================================
       CLEANUP
       Always remove intermediate WORK tables.
       If extraTables=0, also remove the four detail tables.
       ============================================================ */
    proc datasets lib=WORK nolist nowarn;
        delete
            _nv_real _nv_fake _nv_real_t _nv_fake_t _nv_agg
            _cf_r_: _cf_s_: _cf_real _cf_fake _cf_merged
            _cf_summary _cf_agg
            _cv_real_chi _cv_fake_chi _cv_real _cv_fake _cv_agg
            _sp_real _sp_fake _sp_real_long _sp_fake_long _sp_agg
        ;
    quit;

    %if &writeDetails. = 0 %then %do;
        proc datasets lib=&outLib. nolist nowarn;
            delete &prefix.detail_num_univariate
                   &prefix.detail_cat_univariate
                   &prefix.detail_cat_relationship
                   &prefix.detail_num_relationship;
        quit;
    %end;


    %put NOTE: =====================================================;
    %put NOTE: Synthetic Data Comparison Complete                    ;
    %put NOTE: Num Univar   : &sc_numUni.                           ;
    %put NOTE: Cat Univar   : &sc_catUni.                           ;
    %put NOTE: Cat Relation : &sc_catRel.                           ;
    %put NOTE: Num Relation : &sc_numRel.                           ;
    %put NOTE: Output lib   : &outLib.                              ;
    %put NOTE: Detail tables: %sysfunc(ifc(&writeDetails.=1, kept, removed));
    %put NOTE: =====================================================;

%mend syntheticDataComparison;

/*---------------------------------------------------------------------------
  3. Loop over the files
---------------------------------------------------------------------------*/
proc delete data=work.audit_scores work.audit_cat_pairs work.audit_num_pairs
                 work.audit_cat_uni work.audit_num_uni; run;

/* labels one output table of the step and appends it */
%macro _add(src, base);
  %if %sysfunc(exist(work.&src)) %then %do;
    data work._lab;
      length file $80 method $40 eps $8 seed 8 mode $8;
      file = "&file"; method = "&method"; eps = "&eps"; seed = &seed; mode = "&mode";
      set work.&src;
    run;
    proc append base=work.&base data=work._lab force; run;
  %end;
  %else %put WARNING: work.&src not produced for &file;
%mend;

%macro audit(file=, method=, eps=-, seed=1, mode=full);
  %local flt;
  options obs=max replace nosyntaxcheck;

  /* --- load --- */
  %if %upcase(&file) = TEST %then %do;
    data work._syn; set work.test; run;
  %end;
  %else %do;
    %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
      %put WARNING: &synpath/&file not found, skipped.;
      %return;
    %end;
    proc import datafile="&synpath/&file" out=work._syn dbms=csv replace;
      guessingrows=max; run;
    %harmonize(_syn);
  %end;

  /* --- SMOTE files and their baseline: defaulters only --- */
  %if &mode = augment %then %let flt = %str(credit_risk = "bad");
  %else %let flt = ;

  proc delete data=work.a_similarity_scores work.a_detail_num_univariate
                   work.a_detail_cat_univariate work.a_detail_cat_relationship
                   work.a_detail_num_relationship; run;

  %syntheticDataComparison(
      realTable       = WORK.TRAIN,
      synthTable      = WORK._SYN,
      filterCondition = &flt,
      outLib          = WORK,
      summary         = ,
      tablePrefix     = a,
      extraTables     = 1
  );

  /* --- label the outputs and append them --- */
  %_add(a_similarity_scores,       audit_scores);
  %_add(a_detail_cat_relationship, audit_cat_pairs);
  %_add(a_detail_num_relationship, audit_num_pairs);
  %_add(a_detail_cat_univariate,   audit_cat_uni);
  %_add(a_detail_num_univariate,   audit_num_uni);
%mend;

/* baseline: real test set against real training set */
%audit(file=TEST, method=real_test, seed=0, mode=full);
%audit(file=TEST, method=real_test, seed=0, mode=augment);

/* SMOTE in SAS Data and AI Studio (synthetic defaulters only) */
%macro smote_runs;
  %local s;
  %do s = 1 %to 10;
    %audit(file=smote_seed&s..csv, method=smote, seed=&s, mode=augment);
  %end;
%mend;
%smote_runs;

/* TABULARGAN */
%audit(file=tabulargan_e300_orig_seed1.csv,    method=tabulargan_e300_orig,    seed=1);
%audit(file=tabulargan_e300_orig_seed2.csv,    method=tabulargan_e300_orig,    seed=2);
%audit(file=tabulargan_e300_orig_seed3.csv,    method=tabulargan_e300_orig,    seed=3);
%audit(file=tabulargan_e300_default_seed1.csv, method=tabulargan_e300_default, seed=1);
%audit(file=tabulargan_e300_default_seed2.csv, method=tabulargan_e300_default, seed=2);
%audit(file=tabulargan_e300_default_seed3.csv, method=tabulargan_e300_default, seed=3);
%audit(file=tabulargan_e300_ae150_default_seed1.csv, method=tabulargan_e300_ae150_default, seed=1);
%audit(file=tabulargan_e300_ae150_default_seed2.csv, method=tabulargan_e300_ae150_default, seed=2);
%audit(file=tabulargan_e300_ae150_default_seed3.csv, method=tabulargan_e300_ae150_default, seed=3);

/* SAS Data Maker, main series (files of later runs are picked up when present) */
%macro dm_runs;
  %local r e eps;
  %do r = 1 %to 10;
    %do e = 1 %to 3;
      %let eps = %scan(0.1 1 10, &e, %str( ));
      %audit(file=dm_privbayes_eps&eps._run&r..csv, method=dm_privbayes, eps=&eps, seed=&r);
      %audit(file=dm_mst_eps&eps._run&r..csv,       method=dm_mst,       eps=&eps, seed=&r);
    %end;
  %end;
%mend;
%dm_runs;

/* SAS Data Maker, controls and tests with the same columns as the training set */
%audit(file=dm_diag_privbayes_eps10000_seed1.csv,     method=dm_privbayes,     eps=10000, seed=1);
%audit(file=dm_diag_privbayes_eps10000_b10_seed1.csv, method=dm_privbayes_b10, eps=10000, seed=1);
%audit(file=dm_privbayes_eps0.1_b10_run1.csv,         method=dm_privbayes_b10, eps=0.1,   seed=1);
%audit(file=dm_privbayes_eps10_b10_run1.csv,          method=dm_privbayes_b10, eps=10,    seed=1);
%audit(file=dm_diag_mst_eps10000_seed1.csv,   method=dm_mst,                 eps=10000, seed=1);
%audit(file=dm_diag_mst_eps10000_seed2.csv,   method=dm_mst,                 eps=10000, seed=2);
%audit(file=dm_diag_mst_eps10000_seed3.csv,   method=dm_mst,                 eps=10000, seed=3);
%audit(file=dm_diag_mst_nodp_seed1.csv,       method=dm_mst_test_nodp,       eps=none,  seed=1);
%audit(file=dm_diag_mst_nocompress_seed1.csv, method=dm_mst_test_nocompress, eps=10000, seed=1);
%audit(file=dm_diag_mst_iter10000_seed1.csv,  method=dm_mst_test_iter10000,  eps=10000, seed=1);
%audit(file=dm_diag_mst_agelast_seed1.csv,    method=dm_mst_test_agelast,    eps=10000, seed=1);

/* SAS Data Maker, Private Evolution and SMOTE */
%audit(file=dm_pe_eps1_run1.csv,  method=dm_pe, eps=1,  seed=1);
%audit(file=dm_pe_eps10_run1.csv, method=dm_pe, eps=10, seed=1);
%audit(file=dm_pe_eps20_run1.csv, method=dm_pe, eps=20, seed=1);
%audit(file=dm_smote_seed1.csv, method=dm_smote, seed=1, mode=augment);
%audit(file=dm_smote_seed2.csv, method=dm_smote, seed=2, mode=augment);
%audit(file=dm_smote_seed3.csv, method=dm_smote, seed=3, mode=augment);

/* MST of the open-source library dpmm */
%audit(file=dpmm_mst_eps10000_default_seed1.csv,    method=dpmm_mst_default,    eps=10000, seed=1);
%audit(file=dpmm_mst_eps10000_uniform100_seed1.csv, method=dpmm_mst_uniform100, eps=10000, seed=1);
%audit(file=dpmm_mst_eps1_default_seed1.csv,        method=dpmm_mst_default,    eps=1,     seed=1);
%audit(file=dpmm_mst_eps1_uniform100_seed1.csv,     method=dpmm_mst_uniform100, eps=1,     seed=1);

/* PrivBayes of the open-source library dpmm, settings of Budnyuk (2025) */
%macro dpmm_pb_audit;
  %local e d eps;
  %do e = 1 %to 3;
    %let eps = %scan(0.1 5 100, &e, %str( ));
    %do d = 1 %to 4;
      %audit(file=dpmm_privbayes_eps&eps._deg&d._seed1.csv, method=dpmm_privbayes_deg&d, eps=&eps, seed=1);
    %end;
  %end;
%mend;
%dpmm_pb_audit;

/*---------------------------------------------------------------------------
  4. Export
---------------------------------------------------------------------------*/
options obs=max replace nosyntaxcheck;
%macro _exp(ds, name);
  %if %sysfunc(exist(work.&ds)) %then %do;
    proc export data=work.&ds outfile="&outpath/&name..csv" dbms=csv replace; run;
  %end;
  %else %put WARNING: work.&ds is empty, &name..csv not written;
%mend;
%_exp(audit_scores,    audit_step_scores);
%_exp(audit_cat_pairs, audit_step_cat_pairs);
%_exp(audit_num_pairs, audit_step_num_pairs);
%_exp(audit_cat_uni,   audit_step_cat_univariate);
%_exp(audit_num_uni,   audit_step_num_univariate);

/* quick look at the scores */
proc print data=work.audit_scores noobs;
  var method eps seed mode overall_similarity_pct statistical_similarity_pct
      relational_similarity_pct char_corr_pct num_corr_pct;
run;
