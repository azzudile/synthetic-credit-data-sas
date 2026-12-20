/*--------------------------------------------------------------------------
  paths.sas
  The only file to edit before running the programs.

  1. Set ROOT to the folder that holds a copy of this repository on the
     SAS Data and AI Studio file system.
  2. Set CASPATH to the folder of your CASUSER caslib. The CAS actions of
     SMOTE and TABULARGAN write their raw output there, and two programs
     read it back from that folder.
  3. Run this file once at the start of every SAS session, then run the
     programs. They take all their paths from the macro variables below.

  Batch jobs (programs/2_tabulargan/jobs) run in a session of their own, so
  each job includes this file itself: edit the path in its first %include.
--------------------------------------------------------------------------*/

%let root    = /path/to/synthetic-credit-data-sas;   /* edit this line */
%let caspath = /path/to/your/casuser;                /* edit this line */

%global inpath synpath ldpath outpath pylib;
%let inpath  = &root/data;                   /* real training and test files, variants, wine data   */
%let synpath = &root/synthetic/full;         /* synthetic files from the full training set          */
%let ldpath  = &root/synthetic/low_default;  /* reduced training sets and their synthetic files     */
%let outpath = &root/results;                /* CSV results written by the evaluation programs      */
%let pylib   = &root/pylib;                  /* Python packages installed by dpmm_step0.sas (not in git) */
