/* TABULARGAN, step 2, seed 2: default configuration, autoencoder 150 epochs.
   Self-contained: it sets everything it needs, so tabulargan_tuning.sas does not
   have to be edited. Run it as a job (right-click > Deploy as a job or
   Schedule as a job) or with Background Submit. Each run takes about 2 h 20 min.
   tabulargan_tuning.sas must be saved in the folder below. */
%let tg_step   = 2;
%let chosen_ae = 150;
%let tg_seeds  = 2;
%include "/path/to/synthetic-credit-data-sas/config/paths.sas";  /* edit: a job runs in a new session */
%include "&root/programs/2_tabulargan/tabulargan_tuning.sas";
