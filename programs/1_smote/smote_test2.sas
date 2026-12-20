/* Two further checks on how SAS SMOTE generates nominal variables.
   Result so far: PROC SMOTE and the action smote.smoteSample give the same
   records, and every one of the 13 categorical variables comes out close to
   uniform over its categories.
   A. the example of the SAS guide (hmeq, defaulters BAD = 1, seed 10, 1,000
      records): if JOB and REASON also come out uniform there, the behaviour
      does not depend on our data or code;
   B. German Credit with the categories coded as numbers 1, 2, 3, ... and
      declared nominal: if they still come out uniform, the text type of the
      columns is not the cause.
   Run it normally (Run). Send back the PROC FREQ tables.                    */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
cas mysess;
libname mycas cas caslib=casuser;

/*--- A. example of the guide ------------------------------------------------*/
proc casutil; droptable casdata="hmeq" incaslib="casuser" quiet; quit;
data mycas.hmeq; set sampsio.hmeq; run;

proc cas;
  loadactionset "smote";
  smote.smoteSample /
    table="hmeq", nominals={"REASON", "JOB", "BAD"},
    classColumn="BAD", classToAugment=1,
    seed=10, numSamples=1000,
    casout={name="hmeq_out", replace=TRUE};
run;
quit;

/* the action leaves out records with missing values, so the comparison uses
   the complete defaulters only                                              */
data work.h_real; set sampsio.hmeq; where bad = 1;
  if cmiss(reason, job, loan, mortdue, value, yoj, derog, delinq, clage, ninq, clno, debtinc) = 0;
  length source $10; source = "real_bad1"; run;
data work.h_syn;  set mycas.hmeq_out;  length source $10; source = "smote";    run;
data work.h_all;
  length source $10 reason $7 job $7;
  set work.h_real work.h_syn;
run;
title "A. hmeq, real defaulters (BAD = 1) against SMOTE records";
proc freq data=work.h_all;
  tables source * (job reason) / nopercent nocol missing;
run;
title;

/*--- B. German Credit with numeric category codes --------------------------*/
proc import datafile="&root/data/german_credit_train.csv" out=work.train dbms=csv replace;
  guessingrows=max; run;
data work.coded; set work.train; where credit_risk = "bad"; run;

%macro code(v);
  proc sql;
    create table work._l as select distinct &v from work.coded order by &v;
  quit;
  data work._l; set work._l; c_&v = _n_; run;
  proc sql;
    create table work.coded as
      select a.*, b.c_&v from work.coded as a left join work._l as b on a.&v = b.&v;
  quit;
%mend;
%code(other_debtors)
%code(foreign_worker)
%code(housing)
%code(job)
%code(checking_account)

proc casutil; droptable casdata="coded" incaslib="casuser" quiet; quit;
data mycas.coded; set work.coded; run;

proc smote data=mycas.coded seed=1;
  input duration_months credit_amount age_years installment_rate_pct
        residence_since existing_credits num_dependents / level=interval;
  input c_other_debtors c_foreign_worker c_housing c_job c_checking_account / level=nominal;
  sample k=5 numSamples=280;
  output out=mycas.coded_out;
run;

data work.b_all;
  length source $6;
  set work.coded(in=r keep=c_:) mycas.coded_out(keep=c_:);
  source = ifc(r, "real", "smote");
run;
title "B. German Credit defaulters, categories as numeric codes";
proc freq data=work.b_all;
  tables source * (c_other_debtors c_foreign_worker c_housing c_job c_checking_account)
         / nopercent nocol;
run;
title;

cas mysess terminate;
