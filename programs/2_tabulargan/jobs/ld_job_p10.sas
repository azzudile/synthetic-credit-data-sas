/* Low-default, 10% level (54 defaults kept), plus the ten SMOTE seeds.
   Set gan_freq in low_default_scenarios.sas first.
   Submit with Background Submit (right-click the file > Background Submit).
   low_default_scenarios.sas must be in the same folder as this file. */
%let levels = 54;
%let labels = p10;
%let run_smote_main = 1;
%include "/path/to/synthetic-credit-data-sas/config/paths.sas";  /* edit: a job runs in a new session */
%include "&root/programs/1_smote/low_default_scenarios.sas";
