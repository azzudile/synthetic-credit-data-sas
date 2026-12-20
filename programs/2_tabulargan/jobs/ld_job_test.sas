/* Low-default test: 10% level, first draw only.
   Set gan_freq in low_default_scenarios.sas first.
   Submit with Background Submit (right-click the file > Background Submit).
   low_default_scenarios.sas must be in the same folder as this file. */
%let levels = 54;
%let labels = p10;
%let nreps = 1;
%let run_smote_main = 0;
%include "/path/to/synthetic-credit-data-sas/config/paths.sas";  /* edit: a job runs in a new session */
%include "&root/programs/1_smote/low_default_scenarios.sas";
