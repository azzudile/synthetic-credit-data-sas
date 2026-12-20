/* SMOTE: the CAS action smote.smoteSample against PROC SMOTE, same data and
   settings (the 210 real defaulters, k = 5, 280 records, seed 1).
   Why: in the files of the action the categorical variables come out almost
   uniform (other_debtors: none 32 per cent, real 90 per cent; foreign_worker
   no 47 per cent, real 1 per cent), while the guide of the procedure says
   that nominal variables follow SMOTENC. This run shows whether the
   procedure behaves differently. Run it normally (Run), it takes seconds.  */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */

cas mysess;
libname mycas cas caslib=casuser;

proc import datafile="&root/data/german_credit_train.csv" out=work.train dbms=csv replace;
  guessingrows=max; run;
data work.train_bad; set work.train; where credit_risk = "bad"; run;

proc casutil; droptable casdata="cmp_bad" incaslib="casuser" quiet; quit;
data mycas.cmp_bad; set work.train_bad; run;

/* 1. procedure */
proc smote data=mycas.cmp_bad seed=1;
  input duration_months credit_amount age_years installment_rate_pct
        residence_since existing_credits num_dependents / level=interval;
  input checking_account credit_history purpose savings_account employment_since
        personal_status_sex other_debtors property other_installment_plans
        housing job telephone foreign_worker / level=nominal;
  sample k=5 numSamples=280;
  output out=mycas.cmp_proc;
run;

/* 2. action, exactly as in low_default_scenarios.sas */
proc cas;
  loadactionset "smote";
  smote.smoteSample /
    table      = {name="cmp_bad", caslib="casuser"},
    inputs     = {"duration_months","credit_amount","age_years",
                  "installment_rate_pct","residence_since","existing_credits","num_dependents",
                  "checking_account","credit_history","purpose","savings_account",
                  "employment_since","personal_status_sex","other_debtors","property",
                  "other_installment_plans","housing","job","telephone","foreign_worker"},
    nominals   = {"checking_account","credit_history","purpose","savings_account",
                  "employment_since","personal_status_sex","other_debtors","property",
                  "other_installment_plans","housing","job","telephone","foreign_worker"},
    numSamples = 280, k = 5, seed = 1,
    casOut     = {name="cmp_act", caslib="casuser", replace=true};
run;
quit;

/* CAS tables have varchar columns: bring them into WORK first, where they
   become ordinary character columns, then stack the three sources        */
data work.cmp_p; set mycas.cmp_proc; run;
data work.cmp_a; set mycas.cmp_act;  run;
data work.cmp_all;
  length source $8 checking_account $19 credit_history $25 purpose $19
         savings_account $15 employment_since $12 personal_status_sex $23
         other_debtors $12 property $32 other_installment_plans $6 housing $8
         job $41 telephone $14 foreign_worker $3;
  set work.train_bad(in=r) work.cmp_p(in=p) work.cmp_a(in=a);
  if r then source = "real";
  else if p then source = "proc";
  else source = "action";
run;

/* share of each category by source: real, procedure, action */
proc freq data=work.cmp_all;
  tables source * (other_debtors foreign_worker housing checking_account job) / nopercent nocol;
run;

/* the procedure file, for the evaluation program if it turns out right */
data work.cmp_proc; set mycas.cmp_proc; length credit_risk $4; credit_risk = "bad";
  array ints duration_months credit_amount age_years installment_rate_pct
             residence_since existing_credits num_dependents;
  do over ints; ints = round(ints); end;
run;
proc export data=work.cmp_proc outfile="&root/synthetic/full/smote_proc_test_seed1.csv"
            dbms=csv replace; run;

cas mysess terminate;
