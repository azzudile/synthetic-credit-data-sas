# Data Maker runs

SAS Data Maker API 0.145.3, App 0.225.4, Synth 0.59.16. Settings not listed are the defaults of Table 4.6 of the thesis: 100 bins, at most 100 categories, 3 parents for PrivBayes, compressed domains and 1,000 iterations for MST. Downloaded files take the name of their input file and were renamed as below. The metrics that Data Maker reports for each run are in Chapter 4 (Tables 4.7 to 4.10) and, for the later runs, in `data_maker_metrics_extra_runs.csv`.

## Full training data (`german_credit_train.csv`, output row multiplier 1, 700 records)

| File | Model | ε | Other settings | Seed |
|---|---|---|---|---|
| `dm_privbayes_eps0.1_run1.csv` | PrivBayes | 0.1 | | 1 |
| `dm_privbayes_eps1_run1.csv` | PrivBayes | 1 | first pilot | 1 |
| `dm_privbayes_eps10_run1.csv` | PrivBayes | 10 | | 1 |
| `dm_pilot_privbayes_p1_b10_eps1_seed1.csv` | PrivBayes | 1 | 1 parent, 10 bins (pilot) | 1 |
| `dm_privbayes_eps0.1_b10_run1.csv` | PrivBayes | 0.1 | 1 parent, 10 bins (copied from the pilot by mistake, Section 4.5.3) | 1 |
| `dm_privbayes_eps10_b10_run1.csv` | PrivBayes | 10 | 1 parent, 10 bins (as above) | 1 |
| `dm_mst_eps0.1_run1.csv` | MST | 0.1 | | 1 |
| `dm_mst_eps1_run1.csv` | MST | 1 | | 1 |
| `dm_mst_eps10_run1.csv` | MST | 10 | | 1 |
| `dm_diag_privbayes_eps10000_seed1.csv` | PrivBayes | 10,000 | control | 1 |
| `dm_diag_privbayes_eps10000_b10_seed1.csv` | PrivBayes | 10,000 | control, 10 bins | 1 |
| `dm_diag_mst_eps10000_seed1.csv` | MST | 10,000 | control | 1 |
| `dm_diag_mst_eps10000_seed2.csv` | MST | 10,000 | control | 2 |
| `dm_diag_mst_eps10000_seed3.csv` | MST | 10,000 | control | 3 |
| `dm_diag_mst_nodp_seed1.csv` | MST | none | differential privacy switched off | 1 |
| `dm_diag_mst_nocompress_seed1.csv` | MST | 10,000 | domains not compressed | 1 |
| `dm_diag_mst_iter10000_seed1.csv` | MST | 10,000 | 10,000 iterations | 1 |
| `dm_diag_mst_nonumeric_seed1.csv` | MST | 10,000 | input `german_credit_train_nonumeric.csv` | 1 |
| `dm_diag_mst_nonumeric_proplast_seed1.csv` | MST | 10,000 | input `german_credit_train_nonumeric_proplast.csv` | 1 |
| `dm_diag_mst_agelast_seed1.csv` | MST | 10,000 | input `german_credit_train_agelast.csv` | 1 |
| `dm_diag_mst_six_seed1.csv` | MST | 10,000 | input `german_credit_train_six.csv` | 1 |
| `dm_diag_mst_alltext_seed1.csv` | MST | 10,000 | input `german_credit_train_alltext.csv` | 1 |
| `dm_pe_eps1_run1.csv` | Private Evolution | 1 | | 1 |
| `dm_pe_eps10_run1.csv` | Private Evolution | 10 | | 1 |
| `dm_pe_eps20_run1.csv` | Private Evolution | 20 | | 1 |

## SMOTE in Data Maker (`german_credit_train_bad.csv`, the 210 defaulters)

| File | Settings | Seed |
|---|---|---|
| `dm_smote_seed1.csv` | 281 records (second generation of the trained model) | 1 |
| `dm_smote_seed2.csv` | 281 records | 2 |
| `dm_smote_seed3.csv` | 281 records | 3 |
| `dm_smote_x5_seed1.csv` | model of seed 1, output row multiplier 5 | 1 |
| `dm_smote_x20_seed1.csv` | model of seed 1, output row multiplier 20 | 1 |

## Low default setting (`synthetic/low_default`)

`ld_pXX_rY_dm_privbayes_eps1.csv` and `ld_pXX_rY_dm_mst_eps1.csv`: PrivBayes and MST at ε = 1, default settings, trained on the reduced set `ld_pXX_rY_real.csv`, output row multiplier 40, seed equal to the draw Y. Levels p10, p05 and p02 keep 54, 26 and 10 real defaulters; draws 1 to 3.
