/* SMOTE and nominal variables: third set of checks (Section 4.3.3).
   So far: with PROC SMOTE and with the action smote.smoteSample every nominal
   variable comes out close to uniform over its categories, also in the hmeq
   example of the guide (test2 A) and with the categories coded as numbers
   (test2 B). The guide says that nominal variables follow SMOTENC, where the
   category of a new record is taken from its nearest neighbours.

   C. Toy data where the category is fully determined by the interval
      variable: two separate clusters, x around -5 with category A and x
      around +5 with category B, plus a second nominal variable with a rare
      category (8 records out of 400, 2 per cent).
      If the categories come from the neighbours (SMOTENC), a new record with
      x < 0 gets A and the rare category stays rare.
      If the categories are drawn at random, about half of the records with
      x < 0 get B and the rare category rises to about one half.
   D. German Credit defaulters with K=1 and K=20 instead of the default 5.
      If the category depended on the neighbours, K=1 should bring the shares
      back towards the real ones; if it is drawn at random, K changes nothing.

   Run it normally (Run), it takes seconds. Send back the PROC FREQ tables.  */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
cas mysess;
libname mycas cas caslib=casuser;

%let run_c = 0;   /* part C already run on 15 December: set to 1 to run it again */
%macro part_c;
%if &run_c = 1 %then %do;
/*--- C. toy data -----------------------------------------------------------*/
data work.toy;
  call streaminit(2026);
  length grp $1 rare $2;
  do i = 1 to 400;
    if i <= 200 then do; x = rand('normal', -5, 1); grp = 'A'; end;
    else do;             x = rand('normal',  5, 1); grp = 'B'; end;
    z = rand('normal', 0, 1);
    rare = ifc(mod(i, 50) = 0, 'r2', 'r1');
    output;
  end;
  drop i;
run;

proc casutil;
  droptable casdata="toy"     incaslib="casuser" quiet;
  droptable casdata="toy_out" incaslib="casuser" quiet;
quit;
data mycas.toy; set work.toy; run;

proc smote data=mycas.toy seed=1;
  input x z      / level=interval;
  input grp rare / level=nominal;
  sample k=5 numSamples=1000;
  output out=mycas.toy_out;
run;

data work.toy_out;
  set mycas.toy_out;
  length side $7;
  side = ifc(x < 0, 'x < 0', 'x >= 0');
run;

title "C. toy data, real records";
proc freq data=work.toy; tables grp rare; run;
title "C. toy data, SMOTE records: category against the side of x, and the rare category";
proc freq data=work.toy_out;
  tables side * grp / nopercent nocol;
  tables rare;
run;
title;
%end;
%mend;
%part_c

/*--- D. German Credit defaulters, K = 1, 5 and 20 ---------------------------*/
proc import datafile="&root/data/german_credit_train.csv" out=work.train dbms=csv replace;
  guessingrows=max; run;
proc casutil; droptable casdata="t3_bad" incaslib="casuser" quiet; quit;
data mycas.t3_bad; set work.train; where credit_risk = "bad"; run;

%macro smk(k);
  proc casutil; droptable casdata="t3_k&k" incaslib="casuser" quiet; quit;
  proc smote data=mycas.t3_bad seed=1;
    input duration_months credit_amount age_years installment_rate_pct
          residence_since existing_credits num_dependents / level=interval;
    input checking_account credit_history purpose savings_account employment_since
          personal_status_sex other_debtors property other_installment_plans
          housing job telephone foreign_worker / level=nominal;
    sample k=&k numSamples=280;
    output out=mycas.t3_k&k;
  run;
  /* CAS tables have varchar columns: bring them into WORK first, as they are */
  data work.t3_k&k; set mycas.t3_k&k(keep=foreign_worker other_debtors housing checking_account); run;
%mend;
%smk(1)
%smk(5)
%smk(20)

data work.t3_all;
  length source $8 foreign_worker $3 other_debtors $12 housing $8 checking_account $19;
  set work.train(where=(credit_risk = "bad") keep=credit_risk foreign_worker other_debtors housing checking_account in=r)
      work.t3_k1(in=k1) work.t3_k5(in=k5) work.t3_k20(in=k20);
  if r then source = "real";
  else if k1 then source = "k=1";
  else if k5 then source = "k=5";
  else if k20 then source = "k=20";
  drop credit_risk;
run;

title "D. German Credit defaulters: real against SMOTE with K = 1, 5 and 20";
proc freq data=work.t3_all;
  tables source * (foreign_worker other_debtors housing checking_account) / nopercent nocol;
run;
title;

cas mysess terminate;
