/* MST in SAS Data Maker: Cramer's V of every pair of variables, real against
   synthetic, for the control, the four tests A-D and the six new tests
   (Section 4.5.6).
   Why: in the control and in tests A-C the pairs that survive are those with
   age, and in test D those with property, as if only the relations around one
   variable were reproduced. The new runs check what decides that variable:
     seed2, seed3          control with training seed 2 and 3
     agelast               same data, age moved to the last column
     nonumeric_proplast    data of test D, property moved to the last column
     six                   only six categorical columns (three strong pairs)
     alltext               all columns as text: the three interval variables
                           in the fixed bins of Section 3.7.1, the four ordinal
                           ones as categories n1, n2, ...
   Every column is treated as categorical. Numeric columns are converted
   with the fixed bins (duration, amount, age) or as they are (ordinal
   variables), the same as in evaluate_synthetic_data.sas, so the values
   of the control match Table 4.11.
   Files that do not exist yet are skipped with a warning.
   Output: &root/results/mst_pairs.csv, one row per file and pair.                  */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let inpath  = &root/data;
%let synpath = &root/synthetic/full;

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

/* every numeric column becomes text, with the fixed bins for the three
   interval variables                                                       */
%macro _tochar(in, out);
  %local nums i v;
  %let nums = ;
  proc sql noprint;
    select name into :nums separated by ' ' from dictionary.columns
    where libname = 'WORK' and memname = upcase("&in") and type = 'num';
  quit;
  %if %length(&nums) = 0 %then %do;
    data work.&out; set work.&in; run;
    %return;
  %end;
  data work.&out;
    set work.&in;
    %do i = 1 %to %sysfunc(countw(&nums, %str( )));
      %let v = %scan(&nums, &i, %str( ));
      length _c&i $20;
      %if %upcase(&v) = DURATION_MONTHS %then %do; _c&i = put(&v, durf.); %end;
      %else %if %upcase(&v) = CREDIT_AMOUNT %then %do; _c&i = put(&v, amtf.); %end;
      %else %if %upcase(&v) = AGE_YEARS %then %do; _c&i = put(&v, agef.); %end;
      %else %do; _c&i = strip(put(&v, best12.)); %end;
      drop &v;
      rename _c&i = &v;
    %end;
  run;
%mend;

%macro pairs(train=, file=, label=);
  %local cols;
  /* an error in a previous call must not block the following ones */
  options obs=max replace nosyntaxcheck;
  %if not %sysfunc(fileexist(&synpath/&file)) %then %do;
    %put WARNING: &synpath/&file not found, skipped.;
    %return;
  %end;
  %if not %sysfunc(fileexist(&inpath/&train)) %then %do;
    %put WARNING: training file &inpath/&train not found, &label skipped.;
    %return;
  %end;
  proc import datafile="&inpath/&train" out=work._r0 dbms=csv replace;
    guessingrows=max; run;
  proc import datafile="&synpath/&file" out=work._s0 dbms=csv replace;
    guessingrows=max; run;
  %_tochar(_r0, _rc)
  %_tochar(_s0, _sc)
  proc contents data=work._rc out=work._cols(keep=name varnum) noprint; run;
  proc sql noprint;
    select name into :cols separated by ' ' from work._cols order by varnum;
  quit;
  proc iml;
    cv = {&cols};
    use work._rc; read all var cv into R; close work._rc;
    use work._sc; read all var cv into S; close work._sc;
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
    k = ncol(cv); np = k * (k - 1) / 2;
    var_a = j(np, 1, blankstr(32)); var_b = var_a;
    V_real = j(np, 1, .); V_syn = j(np, 1, .); m = 0;
    do i = 1 to k - 1;
      do jj = i + 1 to k;
        m = m + 1;
        var_a[m] = cv[i]; var_b[m] = cv[jj];
        V_real[m] = cramerV(R[,i], R[,jj]);
        V_syn[m]  = cramerV(S[,i], S[,jj]);
      end;
    end;
    create work._pp var {var_a var_b V_real V_syn}; append; close work._pp;
  quit;
  data work._pp;
    length label $40 file $80;
    set work._pp;
    label = "&label"; file = "&file";
  run;
  proc append base=work.pairs data=work._pp force; run;
  %put NOTE: pairs evaluated for &label;
%mend;

proc delete data=work.pairs; run;

/* runs already done */
%pairs(train=german_credit_train.csv,           file=dm_diag_mst_eps10000_seed1.csv,     label=control_seed1)
%pairs(train=german_credit_train.csv,           file=dm_diag_mst_nodp_seed1.csv,         label=A_nodp)
%pairs(train=german_credit_train.csv,           file=dm_diag_mst_nocompress_seed1.csv,   label=B_nocompress)
%pairs(train=german_credit_train.csv,           file=dm_diag_mst_iter10000_seed1.csv,    label=C_iter10000)
%pairs(train=german_credit_train_nonumeric.csv, file=dm_diag_mst_nonumeric_seed1.csv,    label=D_nonumeric)
%pairs(train=german_credit_train.csv,           file=dm_diag_privbayes_eps10000_seed1.csv, label=privbayes_control)
%pairs(train=german_credit_train.csv,           file=dpmm_mst_eps10000_default_seed1.csv, label=dpmm_control)

/* new runs */
%pairs(train=german_credit_train.csv,                    file=dm_diag_mst_eps10000_seed2.csv,         label=control_seed2)
%pairs(train=german_credit_train.csv,                    file=dm_diag_mst_eps10000_seed3.csv,         label=control_seed3)
%pairs(train=german_credit_train_agelast.csv,            file=dm_diag_mst_agelast_seed1.csv,          label=E_agelast)
%pairs(train=german_credit_train_nonumeric_proplast.csv, file=dm_diag_mst_nonumeric_proplast_seed1.csv, label=F_nonumeric_proplast)
%pairs(train=german_credit_train_six.csv,                file=dm_diag_mst_six_seed1.csv,              label=G_six)
%pairs(train=german_credit_train_alltext.csv,            file=dm_diag_mst_alltext_seed1.csv,          label=H_alltext)

options obs=max replace nosyntaxcheck;
proc export data=work.pairs outfile="&root/results/mst_pairs.csv" dbms=csv replace; run;
