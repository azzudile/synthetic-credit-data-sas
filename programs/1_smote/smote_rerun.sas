/* Regenerates every SMOTE file of the low default setting and the ten SMOTE
   seeds of the main experiment.
   Why: in the job ld_job_p10 (and probably in p05 and p02) the connection
   used to move tables between SAS and CAS stopped working after the long
   TABULARGAN training, SMOTE failed and the program exported the previous
   SMOTE table again under the new names. The files written that way are
   wrong, so all SMOTE files are deleted and rebuilt. SMOTE is deterministic
   for a given seed and input, so the files that were right come back equal.
   Run it normally (Run), not as a job: it takes a few minutes and has no
   TABULARGAN training.                                                     */

/* root, caspath and pylib come from config/paths.sas: run it once in the session first */
%let ldp    = &root/synthetic/low_default;
%let mainp  = &root/synthetic/full;

%macro wipe;
  %local lab r s f fref rc;
  %do i_ = 1 %to 3;
    %let lab = %scan(p10 p05 p02, &i_);
    %do r = 1 %to 5;
      %let f = &ldp/ld_&lab._r&r._smote.csv;
      %if %sysfunc(fileexist(&f)) %then %do;
        %let fref = ;
        %let rc = %sysfunc(filename(fref, &f));
        %let rc = %sysfunc(fdelete(&fref));
        %let rc = %sysfunc(filename(fref));
        %put NOTE: deleted &f;
      %end;
    %end;
  %end;
  %do s = 1 %to 10;
    %let f = &mainp/smote_seed&s..csv;
    %if %sysfunc(fileexist(&f)) %then %do;
      %let fref = ;
      %let rc = %sysfunc(filename(fref, &f));
      %let rc = %sysfunc(fdelete(&fref));
      %let rc = %sysfunc(filename(fref));
      %put NOTE: deleted &f;
    %end;
  %end;
%mend;
%wipe;

/* SMOTE only, all levels and draws, plus the ten seeds of the main run */
%let levels = 54 26 10;
%let labels = p10 p05 p02;
%let run_gan = 0;
%let run_smote_main = 1;
%include "&root/programs/1_smote/low_default_scenarios.sas";
