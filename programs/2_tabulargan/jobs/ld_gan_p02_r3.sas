/* TABULARGAN only, level p02 (10 defaults kept), draw 3.
   One training per job: after a training of two to three hours the job can
   no longer move tables between SAS and CAS, so a second training in the
   same job would fail. Run smote_rerun.sas first: the SMOTE file of this
   draw then already exists and is not touched here.
   Schedule as a job, like the earlier ones.                                */
%let levels = 10;
%let labels = p02;
%let reps = 3;
%let run_smote_main = 0;
%include "/path/to/synthetic-credit-data-sas/config/paths.sas";  /* edit: a job runs in a new session */
%include "&root/programs/1_smote/low_default_scenarios.sas";
