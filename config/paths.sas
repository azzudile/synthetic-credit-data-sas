/*--------------------------------------------------------------------------
  paths.sas
  The only file to edit before running the programs.
  Set ROOT to the folder that holds a copy of this repository on the
  SAS Data and AI Studio file system. Every program in programs/ reads
  this file with %include, so no other path needs changing.
--------------------------------------------------------------------------*/

%let root    = /path/to/synthetic-credit-data-sas;   /* edit this line */

%let inpath  = &root/data;                       /* german_credit_train.csv, german_credit_test.csv */
%let varpath = &root/data/variants;              /* training files used in the MST diagnostic runs   */
%let ldreal  = &root/data/low_default;           /* reduced training sets (ld_pXX_rY_real.csv)       */
%let synpath = &root/synthetic/full;             /* synthetic files from the full training set       */
%let ldpath  = &root/synthetic/low_default;      /* synthetic files from the reduced sets            */
%let diagpath= &root/synthetic/diagnostics;      /* Data Maker diagnostic and control runs           */
%let outpath = &root/results;                    /* CSV results written by the evaluation programs   */
