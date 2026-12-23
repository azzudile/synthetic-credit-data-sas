/*******************************************************************************
  Evaluation of synthetic data for the German Credit dataset on SAS Viya
  Thesis: Synthetic by Design (A. Di Lenardo)

  The same evaluation is applied to every synthetic dataset, whatever
  produced it:
    - SMOTE and TABULARGAN, generated with synthetic_german_credit.sas;
    - SAS Data Maker (PrivBayes and MST with differential privacy), as soon
      as the tool is available: the CSV exported from Data Maker are read
      in the same way (see section 4).

  Three families of measures
    FIDELITY  how closely the synthetic data reproduce the real ones
              - TVD   total variation distance per column, averaged
              - JSD   Jensen-Shannon divergence (base 2) per column, averaged
                      (numeric columns grouped into fixed bins)
              - mean absolute difference between Spearman correlation
                matrices (numeric columns) and between Cramer's V
                matrices (nominal columns)
    UTILITY   train on synthetic, test on real (TSTR): logistic regression
              and random forest trained on the synthetic data, AUC on the
              300 real test records ("bad" = event)
    PRIVACY   - share of synthetic records identical to a real training
                record
              - DCR share: share of synthetic records closer to the
                training data than to the test data (0.5 = no memorisation)
              - membership inference AUC: an attacker guesses which real
                records were in the training set from their distance to the
                synthetic data (0.5 = the attacker is guessing)
              Distances are Gower distances (numeric columns scaled by
              their range in the training set, nominal columns 0/1).

  SMOTE is evaluated differently (mode=augment): it creates only "bad"
  records that are added to the real training set, so utility is measured
  on real train + SMOTE records, and fidelity and privacy are measured
  against the real "bad" records.

  Outputs in &outpath: results_by_run.csv (one row per dataset) and
  results_summary.csv (mean and standard deviation per method and epsilon).

  NOTE: written from the SAS documentation, not run here. Check the log
  after the first run; a few names (for example the predicted probability
  column of the random forest, P_credit_riskbad) may differ in your release.
*******************************************************************************/

/* full path of the the repository folder folder: copy it from Properties in SAS Studio */
/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath  = &root/data;                      /* train, test CSV                  */
%let synpath = &root/synthetic/full;            /* synthetic CSV (SAS + Data Maker) */
%let outpath = &root/results;                      /* results                          */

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
  1. Real data, member samples and bins
---------------------------------------------------------------------------*/
proc import datafile="&inpath/german_credit_train.csv" out=work.train
            dbms=csv replace; guessingrows=max; run;
proc import datafile="&inpath/german_credit_test.csv"  out=work.test
            dbms=csv replace; guessingrows=max; run;

data work.train_bad; set work.train; where credit_risk = "bad"; run;
data work.test_bad;  set work.test;  where credit_risk = "bad"; run;

/* "members" for the membership inference test: real training records the
   attacker tries to recognise, as many as the non-members (test records) */
proc surveyselect data=work.train     out=work.members     method=srs
                  sampsize=300 seed=2026 noprint; run;
proc surveyselect data=work.train_bad out=work.members_bad method=srs
                  sampsize=90  seed=2026 noprint; run;

/* fixed, public bins for the numeric columns (same for every method) */
proc format;
  value durf  low-6='a 0-6' 6<-12='b 6-12' 12<-18='c 12-18' 18<-24='d 18-24'
              24<-30='e 24-30' 30<-36='f 30-36' 36<-48='g 36-48'
              48<-60='h 48-60' 60<-high='i 60+';
  value amtf  low-500='a 0-500' 500<-1000='b 500-1000' 1000<-1500='c 1000-1500'
              1500<-2000='d 1500-2000' 2000<-3000='e 2000-3000'
              3000<-4000='f 3000-4000' 4000<-5000='g 4000-5000'
              5000<-7500='h 5000-7500' 7500<-10000='i 7500-10000'
              10000<-15000='j 10000-15000' 15000<-high='k 15000+';
  value agef  low-25='a 18-25' 25<-30='b 25-30' 30<-35='c 30-35' 35<-40='d 35-40'
              40<-45='e 40-45' 45<-50='f 45-50' 50<-55='g 50-55'
              55<-60='h 55-60' 60<-70='i 60-70' 70<-high='j 70+';
run;

/*---------------------------------------------------------------------------
  2. Helper macros
---------------------------------------------------------------------------*/

/* numeric columns read as text (it can happen with exported files) are
   converted back to numbers */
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

/* variables used for the relations measures: interval variables in the
   public bins and ordinal variables as text */
%macro _relprep(in, out);
  data &out;
    set &in;
    length dur_c amt_c age_c $20 ir_c rs_c ec_c nd_c $8;
    dur_c = put(duration_months, durf.);  amt_c = put(credit_amount, amtf.);
    age_c = put(age_years, agef.);
    ir_c = strip(put(installment_rate_pct, best8.)); rs_c = strip(put(residence_since, best8.));
    ec_c = strip(put(existing_credits, best8.));     nd_c = strip(put(num_dependents, best8.));
    keep &nominal credit_risk dur_c amt_c age_c ir_c rs_c ec_c nd_c credit_amount;
  run;
%mend;

/* AUC as the probability that a random "bad" record gets a higher score
   than a random "good" one (Mann-Whitney), ties count one half */
%macro auc(data, p, mvar);
  proc sql noprint;
    select sum(case when a.&p > b.&p then 1 when a.&p = b.&p then 0.5 else 0 end) / count(*)
      into :&mvar trimmed
    from &data(where=(credit_risk = "bad"  and &p ne .)) as a,
         &data(where=(credit_risk = "good" and &p ne .)) as b;
  quit;
%mend;

/*---------------------------------------------------------------------------
  3. Evaluation of one synthetic dataset
     file   CSV file name in &synpath, or REAL for the real-data reference
     method name of the method (smote, tabulargan, dm_privbayes, dm_mst, ...)
     eps    differential privacy budget, "-" if the method has none
     seed   seed or run number
     mode   full (standalone synthetic dataset) or augment (SMOTE)
---------------------------------------------------------------------------*/
%macro evaluate(file=, method=, eps=-, seed=1, mode=full);
  %local nsyn bad tvd jsd sp cv auclr aucrf lrmiss exact dcr mia
         fref pref pmem phol v_ph v_cr v_da v_top_r v_top_s v_all_r v_all_s br_nochk br_other amt_med;
  %let nsyn=.; %let bad=.; %let tvd=.; %let jsd=.; %let sp=.; %let cv=.;
  %let auclr=.; %let aucrf=.; %let lrmiss=.; %let exact=.; %let dcr=.; %let mia=.;

  /* a failed step must not block the following ones */
  options obs=max replace nosyntaxcheck;

  /* files not produced yet are skipped with a warning */
  %if %upcase(&file) ne REAL %then %do;
    %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
      %put WARNING: &synpath/&file not found, skipped.;
      %return;
    %end;
  %end;

  /* --- load --- */
  %if %upcase(&file) = REAL %then %do;
    data work._syn; set work.train; run;
  %end;
  %else %do;
    proc import datafile="&synpath/&file" out=work._syn dbms=csv replace;
      guessingrows=max; run;
    %harmonize(_syn);
  %end;

  /* reference sets: all records, or only "bad" records for SMOTE */
  %if &mode = augment %then %do;
    %let fref = work.train_bad; %let pmem = work.members_bad; %let phol = work.test_bad;
    data work._trn; set work.train work._syn; run;
  %end;
  %else %do;
    %let fref = work.train;     %let pmem = work.members;     %let phol = work.test;
    data work._trn; set work._syn; run;
  %end;

  proc sql noprint;
    select count(*), mean(credit_risk = "bad") into :nsyn trimmed, :bad trimmed
    from work._syn;
  quit;

  ods select none;

  /* --- FIDELITY: TVD and JSD per column --- */
  data work._long;
    set &fref(in=r) work._syn;
    length src $4 var $32 val $60;
    src = ifc(r, "real", "syn");
    array nv{*} &numvars;
    array cv{*} $ &nominal;
    do _i = 1 to dim(nv);
      var = vname(nv{_i});
      select (var);
        when ("duration_months") val = put(nv{_i}, durf.);
        when ("credit_amount")   val = put(nv{_i}, amtf.);
        when ("age_years")       val = put(nv{_i}, agef.);
        otherwise                val = strip(put(nv{_i}, best12.));
      end;
      output;
    end;
    do _i = 1 to dim(cv);
      var = vname(cv{_i}); val = cv{_i}; output;
    end;
    keep src var val;
  run;

  proc sql noprint;
    create table work._cnt as
      select var, val, src, count(*) as n from work._long group by var, val, src;
    create table work._p as
      select var, val, src, n / sum(n) as p from work._cnt group by var, src;
    create table work._w as
      select var, val,
             sum(p * (src = "real")) as pr,
             sum(p * (src = "syn"))  as ps
      from work._p group by var, val;
    create table work._dist as
      select var,
             0.5 * sum(abs(pr - ps)) as tvd,
             0.5 * sum(case when pr > 0 then pr * log2(pr / ((pr + ps) / 2)) else 0 end)
           + 0.5 * sum(case when ps > 0 then ps * log2(ps / ((pr + ps) / 2)) else 0 end) as jsd
      from work._w group by var;
    select mean(tvd), mean(jsd) into :tvd trimmed, :jsd trimmed from work._dist;
  quit;

  /* --- FIDELITY: Spearman and Cramer's V matrices --- */
  proc iml;
    numv = {&numvars};  catv = {&nominal};
    use &fref;     read all var numv into A; read all var catv into Ac; close &fref;
    use work._syn; read all var numv into B; read all var catv into Bc; close work._syn;

    CA = corr(A, "Spearman");  CB = corr(B, "Spearman");
    s = 0; c = 0;
    do i = 1 to ncol(numv) - 1;
      do j = i + 1 to ncol(numv);
        if CA[i,j] ^= . & CB[i,j] ^= . then do;
          s = s + abs(CA[i,j] - CB[i,j]); c = c + 1;
        end;
      end;
    end;
    if c > 0 then call symputx("sp", s / c);

    /* Cramer's V with the bias correction of Bergsma (2013): on small
       samples the plain estimate overstates association */
    start cramerV(a, b);
      DA = design(a); DB = design(b);
      O = DA` * DB; n = nrow(a);
      r = nrow(O); k = ncol(O);
      if r < 2 | k < 2 then return(.);
      E = O[,+] * O[+,] / n;
      phi2  = sum((O - E)##2 / E) / n;
      phi2c = max(0, phi2 - (r - 1) * (k - 1) / (n - 1));
      rc = r - (r - 1)##2 / (n - 1);
      kc = k - (k - 1)##2 / (n - 1);
      if min(rc, kc) <= 1 then return(.);
      return( sqrt(phi2c / (min(rc, kc) - 1)) );
    finish;

    s = 0; c = 0;
    do i = 1 to ncol(catv) - 1;
      do j = i + 1 to ncol(catv);
        va = cramerV(Ac[,i], Ac[,j]);  vb = cramerV(Bc[,i], Bc[,j]);
        if va ^= . & vb ^= . then do;
          s = s + abs(va - vb); c = c + 1;
        end;
      end;
    end;
    if c > 0 then call symputx("cv", s / c);
  quit;

  /* --- RELATIONS: key pairs and relations with default (standalone files
         only; for SMOTE the file holds only "bad" records) ---
     Same bias-corrected Cramer's V as above, on the categorical variables,
     credit_risk, the three interval variables in the public bins of section 1
     and the four ordinal variables: 21 variables, 210 pairs. The ten pairs
     most associated in the real training data are fixed on the real data and
     their mean V is computed in the synthetic data.                        */
  %let v_ph=.; %let v_cr=.; %let v_da=.; %let v_top_r=.; %let v_top_s=.; %let v_all_r=.; %let v_all_s=.;
  %let br_nochk=.; %let br_other=.; %let amt_med=.;
  %if &mode = full %then %do;
    %_relprep(work.train, work._relr)
    %_relprep(work._syn,  work._rels)
    proc iml;
      cv = {&nominal credit_risk dur_c amt_c age_c ir_c rs_c ec_c nd_c};
      use work._relr; read all var cv into R; close work._relr;
      use work._rels; read all var cv into S; read all var {credit_amount} into Sa; close work._rels;
      start cramerV(a, b);
        DA = design(a); DB = design(b);
        O = DA` * DB; n = nrow(a);
        r = nrow(O); k = ncol(O);
        if r < 2 | k < 2 then return(.);
        E = O[,+] * O[+,] / n;
        phi2  = sum((O - E)##2 / E) / n;
        phi2c = max(0, phi2 - (r - 1) * (k - 1) / (n - 1));
        rc = r - (r - 1)##2 / (n - 1);
        kc = k - (k - 1)##2 / (n - 1);
        if min(rc, kc) <= 1 then return(.);
        return( sqrt(phi2c / (min(rc, kc) - 1)) );
      finish;
      start vpair(M, n1, n2) global(cv);
        return( cramerV(M[, loc(upcase(cv) = upcase(n1))], M[, loc(upcase(cv) = upcase(n2))]) );
      finish;
      k = ncol(cv); np = k * (k - 1) / 2;
      vr = j(np, 1, .); vs = j(np, 1, .); m = 0;
      var_a = j(np, 1, blankstr(32)); var_b = var_a;
      do i = 1 to k - 1;
        do jj = i + 1 to k;
          m = m + 1; vr[m] = cramerV(R[,i], R[,jj]); vs[m] = cramerV(S[,i], S[,jj]);
          var_a[m] = cv[i]; var_b[m] = cv[jj];
        end;
      end;
      /* every pair, for the scatter of Section 4.5.6 */
      V_real = vr; V_syn = vs;
      create work._pp var {var_a var_b V_real V_syn}; append; close work._pp;
      vr0 = choose(vr = ., -1, vr);
      call sortndx(ix, vr0, 1, 1);
      top = ix[1:10];
      tr = vr[top]; ts = vs[top]; ok = loc(ts ^= .);
      call symputx("v_top_r", tr[:]);
      /* mean over all 210 pairs: shows whether a generator invents relations */
      okr = loc(vr ^= .); oks = loc(vs ^= .);
      if ncol(okr) > 0 then do; a = vr[okr]; call symputx("v_all_r", a[:]); end;
      if ncol(oks) > 0 then do; b = vs[oks]; call symputx("v_all_s", b[:]); end;
      if ncol(ok) > 0 then do; ts = ts[ok]; call symputx("v_top_s", ts[:]); end;
      call symputx("v_ph", vpair(S, "property", "housing"));
      call symputx("v_cr", vpair(S, "checking_account", "credit_risk"));
      call symputx("v_da", vpair(S, "dur_c", "amt_c"));
      chk = S[, loc(upcase(cv) = "CHECKING_ACCOUNT")]; bad = (S[, loc(upcase(cv) = "CREDIT_RISK")] = "bad");
      no = (chk = "no_checking_account");
      if sum(no) > 0 then call symputx("br_nochk", sum(no # bad) / sum(no));
      if sum(^no) > 0 then call symputx("br_other", sum((^no) # bad) / sum(^no));
      call symputx("amt_med", median(Sa));
    quit;
    data work._rrow;
      length method $40 epsilon $10 file $80;
      method = "&method"; epsilon = "&eps"; seed = &seed; file = "&file";
      V_property_housing = &v_ph; V_checking_default = &v_cr; V_duration_amount = &v_da;
      meanV_top10_real_pairs = &v_top_s; meanV_top10_in_real_data = &v_top_r;
      meanV_all_pairs = &v_all_s; meanV_all_pairs_real = &v_all_r;
      bad_rate_no_checking = &br_nochk; bad_rate_other = &br_other;
      credit_amount_median = &amt_med;
    run;
    proc append base=work.relations data=work._rrow force; run;
    data work._pp;
      length method $40 epsilon $10 file $80;
      set work._pp;
      method = "&method"; epsilon = "&eps"; seed = &seed; file = "&file";
    run;
    proc append base=work.pairs data=work._pp force; run;
  %end;

  /* --- UTILITY: logistic regression (train on _trn, test on real) --- */
  proc logistic data=work._trn;
    class &nominal / param=ref;
    model credit_risk(event="bad") = &numvars &nominal;
    score data=work.test out=work._lrsc;
  run;
  %if %sysfunc(exist(work._lrsc)) %then %do;
    %auc(work._lrsc, P_bad, auclr);
    proc sql noprint;
      select sum(P_bad = .) into :lrmiss trimmed from work._lrsc;
    quit;
    proc delete data=work._lrsc; run;
  %end;

  /* --- UTILITY: random forest in CAS --- */
  /* a forest score left by the previous file must never be reused:
     if CAS is not available, AUC_rf stays missing                      */
  proc delete data=work._rfsc; run;
  proc casutil;
    droptable casdata="_trn"  incaslib="casuser" quiet;
    droptable casdata="_tst"  incaslib="casuser" quiet;
    droptable casdata="_rf"   incaslib="casuser" quiet;
    droptable casdata="_rfsc" incaslib="casuser" quiet;
  quit;
  data mycas._trn; set work._trn; run;
  data mycas._tst; set work.test; run;

  proc forest data=mycas._trn ntrees=300 seed=12345;
    target credit_risk / level=nominal;
    input &numvars / level=interval;
    input &nominal / level=nominal;
    savestate rstore=mycas._rf;
  run;
  proc astore;
    score data=mycas._tst rstore=mycas._rf out=mycas._rfsc copyvars=(credit_risk);
  run;
  data work._rfsc; set mycas._rfsc; p = P_credit_riskbad; run;
  %if %sysfunc(exist(work._rfsc)) %then %do;
    %auc(work._rfsc, p, aucrf);
  %end;
  %else %put WARNING: random forest not scored for &file (is the CAS session active?);

  /* --- PRIVACY: exact copies, DCR share, membership inference --- */
  proc iml;
    numv = {&numvars};  catv = {&nominal};
    use work._syn; read all var numv into Sn; read all var catv into Sc; close work._syn;
    use &fref;     read all var numv into Rn; read all var catv into Rc; close &fref;
    use &pmem;     read all var numv into Mn; read all var catv into Mc; close &pmem;
    use &phol;     read all var numv into Hn; read all var catv into Hc; close &phol;
    use work.train; read all var numv into Tn; close work.train;

    rng = Tn[<>,] - Tn[><,];
    rng = choose(rng = 0, 1, rng);
    np  = ncol(numv) + ncol(catv);

    /* smallest Gower distance between one record (xn, xc) and a set (Yn, Yc) */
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
    exact = (dE < 1e-9)[:];
    dcr   = ((dM < dH) + 0.5 # (dM = dH))[:];

    /* attacker's score: closer to the synthetic data = more likely a member */
    sm = j(nrow(Mn), 1, .);  sh = j(nrow(Hn), 1, .);
    do i = 1 to nrow(Mn); sm[i] = -mind(Mn[i,], Mc[i,], Sn, Sc); end;
    do i = 1 to nrow(Hn); sh[i] = -mind(Hn[i,], Hc[i,], Sn, Sc); end;
    D   = repeat(sm, 1, nrow(sh)) - repeat(sh`, nrow(sm), 1);
    mia = ((D > 0) + 0.5 # (D = 0))[:];

    call symputx("exact", exact);
    call symputx("dcr",   dcr);
    call symputx("mia",   mia);
  quit;

  ods select all;

  /* --- one row of results --- */
  data work._row;
    length method $40 epsilon $10 file $80;
    method = "&method"; epsilon = "&eps"; seed = &seed; file = "&file";
    n_records = &nsyn; bad_share = &bad;
    TVD = &tvd; JSD = &jsd; spearman_diff = &sp; cramersV_diff = &cv;
    AUC_logreg = &auclr; AUC_rf = &aucrf; lr_unscored_test = &lrmiss;
    exact_copies = &exact; DCR_share = &dcr; MIA_AUC = &mia;
  run;
  proc append base=work.results data=work._row force; run;
  %put NOTE: evaluated &method eps=&eps seed=&seed;
%mend;

/*---------------------------------------------------------------------------
  4. Runs to evaluate
---------------------------------------------------------------------------*/
proc delete data=work.results work.relations work.pairs; run;

/* reference: the real training data compared with themselves */
%evaluate(file=REAL, method=real_data, eps=-, seed=0, mode=full);

/* SMOTE (baseline) */
%evaluate(file=smote_seed1.csv, method=smote, seed=1, mode=augment);
%evaluate(file=smote_seed2.csv, method=smote, seed=2, mode=augment);
%evaluate(file=smote_seed3.csv, method=smote, seed=3, mode=augment);
%evaluate(file=smote_seed4.csv, method=smote, seed=4, mode=augment);
%evaluate(file=smote_seed5.csv, method=smote, seed=5, mode=augment);
%evaluate(file=smote_seed6.csv, method=smote, seed=6, mode=augment);
%evaluate(file=smote_seed7.csv, method=smote, seed=7, mode=augment);
%evaluate(file=smote_seed8.csv, method=smote, seed=8, mode=augment);
%evaluate(file=smote_seed9.csv, method=smote, seed=9, mode=augment);
%evaluate(file=smote_seed10.csv, method=smote, seed=10, mode=augment);

/* TABULARGAN */
%evaluate(file=tabulargan_seed1.csv, method=tabulargan, seed=1);
%evaluate(file=tabulargan_seed2.csv, method=tabulargan, seed=2);
%evaluate(file=tabulargan_seed3.csv, method=tabulargan, seed=3);

/* TABULARGAN, second series (tabulargan_tuning.sas)
   Step 1: seed 1, 300 epochs, with and without useOrigLevelFreq.
   Choose the configuration ONLY on the measures computed on the training
   data (bad_share closest to 0.30, lower TVD, JSD, spearman_diff,
   cramersV_diff), never on the AUC: the AUC uses the test set.
   Step 2: seeds 2 and 3 of the chosen configuration (files that do not
   exist yet are simply skipped).                                          */
%evaluate(file=tabulargan_e300_orig_seed1.csv,    method=tabulargan_e300_orig,    seed=1);
%evaluate(file=tabulargan_e300_orig_seed2.csv,    method=tabulargan_e300_orig,    seed=2);
%evaluate(file=tabulargan_e300_orig_seed3.csv,    method=tabulargan_e300_orig,    seed=3);
%evaluate(file=tabulargan_e300_default_seed1.csv, method=tabulargan_e300_default, seed=1);
%evaluate(file=tabulargan_e300_default_seed2.csv, method=tabulargan_e300_default, seed=2);
%evaluate(file=tabulargan_e300_default_seed3.csv, method=tabulargan_e300_default, seed=3);
/* Step 3: autoencoder trained for 150 epochs instead of 3 (seed 1 is the
   test; seeds 2 and 3 exist only if 150 is chosen)                        */
%evaluate(file=tabulargan_e300_ae150_default_seed1.csv, method=tabulargan_e300_ae150_default, seed=1);
%evaluate(file=tabulargan_e300_ae150_default_seed2.csv, method=tabulargan_e300_ae150_default, seed=2);
%evaluate(file=tabulargan_e300_ae150_default_seed3.csv, method=tabulargan_e300_ae150_default, seed=3);

/* SAS Data Maker: train on german_credit_train.csv only (never the test
   file), generate 700 records per run, export as CSV with the names below.
   Up to ten runs per setting; files that do not exist yet are skipped.   */
%macro dm_runs;
  %local r e eps;
  %do r = 1 %to 10;
    %do e = 1 %to 3;
      %let eps = %scan(0.1 1 10, &e, %str( ));
      %evaluate(file=dm_privbayes_eps&eps._run&r..csv, method=dm_privbayes, eps=&eps, seed=&r);
      %evaluate(file=dm_mst_eps&eps._run&r..csv,       method=dm_mst,       eps=&eps, seed=&r);
    %end;
  %end;
%mend;
%dm_runs;

/* Controls at epsilon = 10,000 and the MST tests of Data Maker (Section 4.5.6),
   and the MST of the open-source library dpmm run from SAS with PROC PYTHON.
   Test D (MST without the numerical columns) is evaluated below only on the
   relations, with a reduced macro. Files that do not exist are skipped.     */
%evaluate(file=dm_diag_mst_eps10000_seed1.csv,        method=dm_mst,       eps=10000, seed=1);
%evaluate(file=dm_diag_privbayes_eps10000_seed1.csv,  method=dm_privbayes, eps=10000, seed=1);
/* first PrivBayes runs of the series at eps 0.1, 10 and 10,000, trained by mistake with
   10 bins instead of 100 (3 parents): kept as a check on the effect of the bins */
%evaluate(file=dm_diag_privbayes_eps10000_b10_seed1.csv, method=dm_privbayes_b10, eps=10000, seed=1);
%evaluate(file=dm_privbayes_eps0.1_b10_run1.csv,         method=dm_privbayes_b10, eps=0.1,   seed=1);
%evaluate(file=dm_privbayes_eps10_b10_run1.csv,          method=dm_privbayes_b10, eps=10,    seed=1);
%evaluate(file=dm_diag_mst_nodp_seed1.csv,            method=dm_mst_test_nodp,       eps=none,  seed=1);
%evaluate(file=dm_diag_mst_nocompress_seed1.csv,      method=dm_mst_test_nocompress, eps=10000, seed=1);
%evaluate(file=dm_diag_mst_iter10000_seed1.csv,       method=dm_mst_test_iter10000,  eps=10000, seed=1);
/* further MST runs (Section 4.5.6): control with training seeds 2 and 3, and
   the same data with age moved to the last column                          */
%evaluate(file=dm_diag_mst_eps10000_seed2.csv,        method=dm_mst,                 eps=10000, seed=2);
%evaluate(file=dm_diag_mst_eps10000_seed3.csv,        method=dm_mst,                 eps=10000, seed=3);
%evaluate(file=dm_diag_mst_agelast_seed1.csv,         method=dm_mst_test_agelast,    eps=10000, seed=1);
/* Private Evolution of Data Maker on the full training data (700 records,
   output size fixed by the product), and SMOTE of Data Maker trained on the
   210 real defaulters only, 280 records, to compare with smote.smoteSample */
%evaluate(file=dm_pe_eps1_run1.csv,   method=dm_pe, eps=1,  seed=1);
%evaluate(file=dm_pe_eps10_run1.csv,  method=dm_pe, eps=10, seed=1);
%evaluate(file=dm_pe_eps20_run1.csv,  method=dm_pe, eps=20, seed=1);
%evaluate(file=dm_smote_seed1.csv, method=dm_smote, seed=1, mode=augment);
%evaluate(file=dm_smote_seed2.csv, method=dm_smote, seed=2, mode=augment);
%evaluate(file=dm_smote_seed3.csv, method=dm_smote, seed=3, mode=augment);

/* Test D: MST trained without duration, amount and age. The file has 18
   columns, so only the relations are measured, on the 18 variables left
   (153 pairs), with the same corrected Cramer V. The row goes into
   relations_by_run.csv; the measures of the three numerical variables stay
   missing.                                                                 */
%macro _rp(in, out);
  data &out;
    set &in;
    length ir_c rs_c ec_c nd_c $8;
    ir_c = strip(put(installment_rate_pct, best8.)); rs_c = strip(put(residence_since, best8.));
    ec_c = strip(put(existing_credits, best8.));     nd_c = strip(put(num_dependents, best8.));
    keep &nominal credit_risk ir_c rs_c ec_c nd_c;
  run;
%mend;
%macro relations_reduced(file=, method=, eps=, seed=1);
  %local v_ph v_cr v_top_r v_top_s v_all_r v_all_s br_nochk br_other;
  %let v_ph=.; %let v_cr=.; %let v_top_r=.; %let v_top_s=.; %let v_all_r=.; %let v_all_s=.;
  %let br_nochk=.; %let br_other=.;
  %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
    %put WARNING: &synpath/&file not found, skipped.;
    %return;
  %end;
  proc import datafile="&synpath/&file" out=work._syn dbms=csv replace;
    guessingrows=max; run;
  %harmonize(_syn);
  %_rp(work.train, work._relr)
  %_rp(work._syn,  work._rels)
  proc iml;
    cv = {&nominal credit_risk ir_c rs_c ec_c nd_c};
    use work._relr; read all var cv into R; close work._relr;
    use work._rels; read all var cv into S; close work._rels;
    start cramerV(a, b);
      DA = design(a); DB = design(b);
      O = DA` * DB; n = nrow(a);
      r = nrow(O); k = ncol(O);
      if r < 2 | k < 2 then return(.);
      E = O[,+] * O[+,] / n;
      phi2  = sum((O - E)##2 / E) / n;
      phi2c = max(0, phi2 - (r - 1) * (k - 1) / (n - 1));
      rc = r - (r - 1)##2 / (n - 1);
      kc = k - (k - 1)##2 / (n - 1);
      if min(rc, kc) <= 1 then return(.);
      return( sqrt(phi2c / (min(rc, kc) - 1)) );
    finish;
    start vpair(M, n1, n2) global(cv);
      return( cramerV(M[, loc(upcase(cv) = upcase(n1))], M[, loc(upcase(cv) = upcase(n2))]) );
    finish;
    k = ncol(cv); np = k * (k - 1) / 2;
    vr = j(np, 1, .); vs = j(np, 1, .); m = 0;
    do i = 1 to k - 1;
      do jj = i + 1 to k;
        m = m + 1; vr[m] = cramerV(R[,i], R[,jj]); vs[m] = cramerV(S[,i], S[,jj]);
      end;
    end;
    vr0 = choose(vr = ., -1, vr);
    call sortndx(ix, vr0, 1, 1);
    top = ix[1:10];
    tr = vr[top]; ts = vs[top]; ok = loc(ts ^= .);
    call symputx("v_top_r", tr[:]);
    if ncol(ok) > 0 then do; ts = ts[ok]; call symputx("v_top_s", ts[:]); end;
    okr = loc(vr ^= .); oks = loc(vs ^= .);
    if ncol(okr) > 0 then do; a = vr[okr]; call symputx("v_all_r", a[:]); end;
    if ncol(oks) > 0 then do; b = vs[oks]; call symputx("v_all_s", b[:]); end;
    call symputx("v_ph", vpair(S, "property", "housing"));
    call symputx("v_cr", vpair(S, "checking_account", "credit_risk"));
    chk = S[, loc(upcase(cv) = "CHECKING_ACCOUNT")]; bad = (S[, loc(upcase(cv) = "CREDIT_RISK")] = "bad");
    no = (chk = "no_checking_account");
    if sum(no) > 0 then call symputx("br_nochk", sum(no # bad) / sum(no));
    if sum(^no) > 0 then call symputx("br_other", sum((^no) # bad) / sum(^no));
  quit;
  data work._rrow;
    length method $40 epsilon $10 file $80;
    method = "&method"; epsilon = "&eps"; seed = &seed; file = "&file";
    V_property_housing = &v_ph; V_checking_default = &v_cr; V_duration_amount = .;
    meanV_top10_real_pairs = &v_top_s; meanV_top10_in_real_data = &v_top_r;
    meanV_all_pairs = &v_all_s; meanV_all_pairs_real = &v_all_r;
    bad_rate_no_checking = &br_nochk; bad_rate_other = &br_other;
    credit_amount_median = .;
  run;
  proc append base=work.relations data=work._rrow force; run;
  %put NOTE: relations evaluated for &method (18 variables);
%mend;
%relations_reduced(file=dm_diag_mst_nonumeric_seed1.csv, method=dm_mst_test_nonumeric_18var, eps=10000, seed=1);
%evaluate(file=dpmm_mst_eps10000_default_seed1.csv,    method=dpmm_mst_default,    eps=10000, seed=1);
%evaluate(file=dpmm_mst_eps10000_uniform100_seed1.csv, method=dpmm_mst_uniform100, eps=10000, seed=1);
%evaluate(file=dpmm_mst_eps1_default_seed1.csv,        method=dpmm_mst_default,    eps=1,     seed=1);
%evaluate(file=dpmm_mst_eps1_uniform100_seed1.csv,     method=dpmm_mst_uniform100, eps=1,     seed=1);

/* PrivBayes of the open-source library dpmm, settings of Budnyuk (2025) */
%macro dpmm_pb_runs;
  %local e d eps;
  %do e = 1 %to 3;
    %let eps = %scan(0.1 5 100, &e, %str( ));
    %do d = 1 %to 4;
      %evaluate(file=dpmm_privbayes_eps&eps._deg&d._seed1.csv, method=dpmm_privbayes_deg&d, eps=&eps, seed=1);
    %end;
  %end;
%mend;
%dpmm_pb_runs;

/* AIM of the open-source library dpmm (dpmm_aim.sas); missing files are skipped */
%macro dpmm_aim_runs;
  %local e s eps;
  %do e = 1 %to 3;
    %let eps = %scan(1 10 10000, &e, %str( ));
    %do s = 1 %to 3;
      %evaluate(file=dpmm_aim_eps&eps._seed&s..csv, method=dpmm_aim, eps=&eps, seed=&s);
    %end;
  %end;
%mend;
%dpmm_aim_runs;

/*---------------------------------------------------------------------------
  5. Summary and export
---------------------------------------------------------------------------*/
proc sort data=work.results; by method epsilon seed; run;

proc means data=work.results noprint nway;
  class method epsilon;
  var bad_share TVD JSD spearman_diff cramersV_diff AUC_logreg AUC_rf
      exact_copies DCR_share MIA_AUC;
  output out=work.summary(drop=_type_ rename=(_freq_=runs))
         mean= std= / autoname;
run;

proc export data=work.results outfile="&outpath/results_by_run.csv"
            dbms=csv replace; run;
proc export data=work.summary outfile="&outpath/results_summary.csv"
            dbms=csv replace; run;
proc sort data=work.relations; by method epsilon seed; run;
proc export data=work.relations outfile="&outpath/relations_by_run.csv"
            dbms=csv replace; run;
proc export data=work.pairs outfile="&outpath/relations_pairs.csv"
            dbms=csv replace; run;

proc print data=work.summary noobs; format _numeric_ 8.3; run;

cas mysess terminate;
