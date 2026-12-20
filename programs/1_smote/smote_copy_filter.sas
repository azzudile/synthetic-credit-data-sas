/* Reset the SAS session before running this program.
   smote_copy_filter.sas
   Does removing exact copies make the SMOTE files of SAS Data Maker safe?
   (Sections 4.5.8 and 5.4)
   For each file, the program computes the three privacy measures of
   evaluate_synthetic_data.sas, with the same code and the same samples:
     - share of synthetic records identical to a real training defaulter
       (Gower distance below 1e-9 on the 20 predictors);
     - DCR share: share of synthetic records closer to the training defaulters
       than to the test defaulters (0.5 = no memorisation);
     - membership inference AUC on the same 90 training defaulters (members,
       PROC SURVEYSELECT with seed 2026) against the test defaulters (0.5 = the
       attacker is guessing).
   It computes them twice: on the file as generated, and on the file after the
   exact copies have been removed, which is what a simple copy filter would do.
   The values "as generated" of dm_smote_seed1-3 must match results_by_run.csv:
   this is the check that the code is the same.
   Files (in synthetic/full; those that do not exist are skipped):
     dm_smote_seed1.csv, dm_smote_seed2.csv, dm_smote_seed3.csv (281 records)
     dm_smote_x5_seed1.csv (1,050), dm_smote_x20_seed1.csv (4,200)
   Output: &root/results/smote_copy_filter.csv                                         */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath  = &root/data;
%let synpath = &root/synthetic/full;

%let interval = duration_months credit_amount age_years;
%let ordinal  = installment_rate_pct residence_since existing_credits num_dependents;
%let numvars  = &interval &ordinal;
%let nominal  = checking_account credit_history purpose savings_account
                employment_since personal_status_sex other_debtors property
                other_installment_plans housing job telephone foreign_worker;

/* real data and the member sample, exactly as in evaluate_synthetic_data.sas */
proc import datafile="&inpath/german_credit_train.csv" out=work.train
            dbms=csv replace; guessingrows=max; run;
proc import datafile="&inpath/german_credit_test.csv"  out=work.test
            dbms=csv replace; guessingrows=max; run;
data work.train_bad; set work.train; where credit_risk = "bad"; run;
data work.test_bad;  set work.test;  where credit_risk = "bad"; run;
proc surveyselect data=work.train_bad out=work.members_bad method=srs
                  sampsize=90 seed=2026 noprint; run;

proc delete data=work.filter_results; run;

%macro filter(file=);
  %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
    %put WARNING: &file not found, skipped.;
    %return;
  %end;
  proc import datafile="&synpath/&file" out=work._syn dbms=csv replace;
    guessingrows=max; run;

  proc iml;
    numv = {&numvars};  catv = {&nominal};
    use work._syn;        read all var numv into Sn; read all var catv into Sc; close work._syn;
    use work.train_bad;   read all var numv into Rn; read all var catv into Rc; close work.train_bad;
    use work.members_bad; read all var numv into Mn; read all var catv into Mc; close work.members_bad;
    use work.test_bad;    read all var numv into Hn; read all var catv into Hc; close work.test_bad;
    use work.train;       read all var numv into Tn; close work.train;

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

    /* DCR share and membership inference AUC for a synthetic set (An, Ac) */
    start privacy(An, Ac, Mn, Mc, Hn, Hc);
      nS = nrow(An);
      dM = j(nS, 1, .); dH = j(nS, 1, .);
      do i = 1 to nS;
        dM[i] = mind(An[i,], Ac[i,], Mn, Mc);
        dH[i] = mind(An[i,], Ac[i,], Hn, Hc);
      end;
      dcr = ((dM < dH) + 0.5 # (dM = dH))[:];
      sm = j(nrow(Mn), 1, .);  sh = j(nrow(Hn), 1, .);
      do i = 1 to nrow(Mn); sm[i] = -mind(Mn[i,], Mc[i,], An, Ac); end;
      do i = 1 to nrow(Hn); sh[i] = -mind(Hn[i,], Hc[i,], An, Ac); end;
      D   = repeat(sm, 1, nrow(sh)) - repeat(sh`, nrow(sm), 1);
      mia = ((D > 0) + 0.5 # (D = 0))[:];
      return( dcr || mia );
    finish;

    nS = nrow(Sn);
    dE = j(nS, 1, .);
    do i = 1 to nS; dE[i] = mind(Sn[i,], Sc[i,], Rn, Rc); end;
    copies = (dE < 1e-9)[+];
    keep   = loc(dE >= 1e-9);

    pa = privacy(Sn, Sc, Mn, Mc, Hn, Hc);
    if ncol(keep) > 0 then pf = privacy(Sn[keep,], Sc[keep,], Mn, Mc, Hn, Hc);
    else pf = {. .};

    /* real defaulters copied at least once */
    nR = nrow(Rn); hit = j(nR, 1, 0);
    do r = 1 to nR; hit[r] = (mind(Rn[r,], Rc[r,], Sn, Sc) < 1e-9); end;

    call symputx("n",       nS);
    call symputx("copies",  copies);
    call symputx("copied",  hit[+]);
    call symputx("dcr_all", pa[1]);  call symputx("mia_all", pa[2]);
    call symputx("dcr_flt", pf[1]);  call symputx("mia_flt", pf[2]);
  quit;

  data work._row;
    length file $40;
    file = "&file"; records = &n; exact_copies = &copies;
    real_defaulters_copied = &copied; records_after_filter = &n - &copies;
    DCR_share_as_generated = &dcr_all; MIA_AUC_as_generated = &mia_all;
    DCR_share_after_filter = &dcr_flt; MIA_AUC_after_filter = &mia_flt;
  run;
  proc append base=work.filter_results data=work._row force; run;
  %put NOTE: copy filter done for &file;
%mend;

%filter(file=dm_smote_seed1.csv);
%filter(file=dm_smote_seed2.csv);
%filter(file=dm_smote_seed3.csv);
%filter(file=dm_smote_x5_seed1.csv);
%filter(file=dm_smote_x20_seed1.csv);

proc export data=work.filter_results outfile="&root/results/smote_copy_filter.csv"
            dbms=csv replace; run;
proc print data=work.filter_results noobs; format _numeric_ 8.3; run;
