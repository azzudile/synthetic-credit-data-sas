# Synthetic credit data in SAS

This repository goes with the MSc thesis *Evaluating privacy-preserving synthetic credit data: SMOTE, TABULARGAN and ε-differentially private generators in SAS Data & AI Studio and SAS Data Maker*, written by Azzurra Di Lenardo for the Master's degree in Applied Data Science for Banking and Finance at Università Cattolica del Sacro Cuore (supervisor Prof. Giampiero Remotti, co-supervisor Prof. Giovanni Guastella), in collaboration with SAS Italy.

The thesis compares the ways of producing synthetic copies of a small credit table that a bank using SAS has at hand: SMOTE and PROC TABULARGAN in SAS Data and AI Studio, the generators of SAS Data Maker (PrivBayes, MST, Private Evolution, SMOTE), and, as a reference, the open-source library dpmm. Each synthetic table is measured in three ways: how closely it resembles the real data, how well a scorecard trained on it ranks real borrowers, and how much it reveals about the people in the training data.

Every result in Chapter 4 of the thesis comes from a run in SAS Data and AI Studio or SAS Data Maker. Part of the code is Python executed inside SAS through PROC PYTHON: dpmm, the attacks and the bootstrap. Two steps were done outside SAS, in Python: the split of the German Credit data into training and test sets and the fifteen reduced sets of the low default setting, prepared once before the experiment, and the drawing of the figures from the result files. The repository holds the programs, the real and synthetic files and the result files, so that each table and figure can be traced back to the program that produced it. Appendix A of the thesis lists the programs; the table below adds where each one lives here.

## Environment

| Component | Version |
|---|---|
| SAS Data and AI Studio | 2026.09 |
| SAS Data Maker | API 0.145.3, App 0.225.4, Synth 0.59.16 |
| Python of PROC PYTHON | 3.12, with pandas 3; packages for dpmm in `programs/3_dpmm/README.md` |

## Structure

```
config/          paths.sas: the only file to edit (and run once per session)
data/            real training and test sets, training variants for the MST tests, wine data
programs/
  1_smote/       SMOTE runs, low default scenarios, nominal-variable checks, attacks on SMOTE
  2_tabulargan/  TABULARGAN tuning; jobs/ holds the batch jobs for the long trainings
  3_dpmm/        dpmm (MST and PrivBayes) through PROC PYTHON, with the patched source
  4_evaluation/  evaluation of every synthetic file and the further checks
synthetic/
  full/          synthetic files generated from the full training set (700 records)
  low_default/   the fifteen reduced training sets and the synthetic files generated from them
data_maker/      settings of every Data Maker run, extra metrics and screenshots
results/         CSV outputs of the programs (English names, as in the thesis)
figures/         figures of the thesis; scripts/ holds the Python scripts that draw them
```

The reduced training sets of the low default setting (`ld_pXX_rY_real.csv`) sit in `synthetic/low_default` next to the files generated from them, because the programs read both from the same folder. They contain only real records.

## How to run

1. Copy the repository to the file system of SAS Data and AI Studio.
2. Edit `root` and `caspath` in `config/paths.sas` and run it once in the session.
3. Generators:
   - `programs/1_smote/low_default_scenarios.sas` makes the ten SMOTE seeds and the SMOTE and TABULARGAN files of the low default setting. The TABULARGAN trainings are long and were run as batch jobs (`programs/2_tabulargan/jobs`); `smote_rerun.sas` rebuilds every SMOTE file after a connection fault in those jobs.
   - `programs/2_tabulargan/tabulargan_tuning.sas` makes the TABULARGAN files of the full training data (the seeds 2 and 3 through the jobs `tabulargan_job_seed2/3.sas`).
   - `programs/3_dpmm/dpmm_step0.sas` installs dpmm into `pylib/` (reset the session afterwards); then `dpmm_step1.sas` (MST) and `dpmm_privbayes.sas`.
   - The Data Maker files were made in the Data Maker interface with the settings in `data_maker/versions.md`.
4. Evaluation: `programs/4_evaluation/evaluate_synthetic_data.sas` first, then `evaluate_bank_measures.sas`. Both skip any synthetic file that is missing. The other programs in that folder are independent checks.

| Program (folder) | Section of the thesis | Main outputs in `results/` |
|---|---|---|
| `low_default_scenarios.sas` (1) | 4.3, 4.4, 4.6.2 | synthetic files |
| `smote_rerun.sas` (1) | 4.3 | synthetic files |
| `smote_compare.sas`, `smote_test2.sas`, `smote_test3.sas` (1) | 4.3.3 | PROC FREQ tables in the log |
| `smote_reconstruction.sas` (1) | 4.3.4 | `smote_reconstruction.csv` |
| `smote_reconstruction_dm.sas` (1) | 4.3.4 | `smote_reconstruction_dm.csv` |
| `smote_copy_filter.sas` (1) | 4.5.8 | `smote_copy_filter.csv` |
| `tabulargan_tuning.sas` (2) | 4.4 | synthetic files, `tabulargan_out_of_range.csv` in `synthetic/` |
| `dpmm_step0.sas`, `dpmm_step1.sas` (3) | 4.5.6 | synthetic files |
| `dpmm_privbayes.sas` (3) | 4.5.5 | synthetic files |
| `dpmm_mst_repeat.sas` (3) | 4.5.6 | `dpmm_mst_repeat.csv` |
| `dpmm_privbayes_high_eps.sas` (3) | 4.5.5 | `dpmm_privbayes_high_eps.csv` |
| `dpmm_wine_check.sas`, `dpmm_wine_repeat.sas` (3) | 4.5.5 | `wine_privbayes_check.csv`, `wine_privbayes_repeat.csv` |
| `evaluate_synthetic_data.sas` (4) | 4.3–4.6 | `results_by_run.csv`, `results_summary.csv`, `relations_by_run.csv`, `relations_pairs.csv` |
| `evaluate_bank_measures.sas` (4) | 4.6.1, 4.6.2 | `bank_results.csv`, `bank_results_summary.csv`, `calibration_deciles.csv`, `low_default_results.csv`, `low_default_summary.csv`, `fairness_bias_metrics.csv`, `fairness_group_metrics.csv` |
| `ld_firth_check.sas` (4) | 4.6.2 | `low_default_results_firth.csv`, `low_default_firth_summary.csv` |
| `ld_bootstrap_check.sas` (4) | 4.6.2 | `ld_bootstrap_auc.csv`, `ld_bootstrap_draws.csv`, `ld_bootstrap_levels.csv` |
| `hmeq_smote_scale.sas` (4) | 4.6.3 | `hmeq_scale_auc.csv`, `hmeq_scale_draws.csv`, `hmeq_scale_levels.csv` |
| `audit_step_check.sas` (4) | 4.6.4 | `audit_step_scores.csv` and the pair and univariate files |
| `extra_checks.sas` (4) | 4.5.6 | `extra_checks.csv` |
| `dm_mi_check.sas` (4) | 4.5.6 | `dm_mi_check.csv` |
| `mst_test2.sas` (4) | 4.5.6 | `mst_pairs.csv` |
| `count_checks.sas` (4) | 4.3, 4.5, 4.4.5 | `low_default_profile.csv`, `smote_categories.csv`, `smote_medians.csv`, `pilot_categories.csv`, `tg_spearman.csv` |

`audit_step_check.sas` contains, unchanged, the code of the custom step "SDG – Audit Synthetic Data Utility" (version 1.1) published by SAS in [sassoftware/sas-studio-custom-steps](https://github.com/sassoftware/sas-studio-custom-steps); see that repository for its licence.

## Figures

The scripts in `figures/scripts` are run from the root of the repository with Python 3 (pandas, numpy, matplotlib, Pillow), for example `python3 figures/scripts/fig_ld.py`. They read `results/`, `data/` and `data_maker/screenshots/` and write into `figures/`. `fig_oor.py` also needs the raw TABULARGAN output before rounding, which is not kept in the repository. The figures of Chapters 1 to 3 are drawn by `make_figs12.py` and `make_figs.py`.

## Data

- **German Credit data.** Hofmann, H. (1994). *Statlog (German credit data)* [Data set]. UCI Machine Learning Repository. https://doi.org/10.24432/C5NC77. Licensed under CC BY 4.0. The 1,000 records were split once into 700 for training and 300 for testing, with 30 per cent defaulters in both. The files keep the Statlog labels of the categories; several of these labels are wrong, and the thesis uses the corrected meanings of Grömping, U. (2019), *South German credit data: Correcting a widely used data set*, Report 4/2019, Beuth University of Applied Sciences Berlin. See `data/README.md`.
- **Home equity data (HMEQ).** Read by `hmeq_smote_scale.sas` from `SASHELP.HOMEEQUITY`, which ships with SAS Viya; not copied here.
- **Wine data.** The three files in `data/wine` come from the dpmm repository (https://github.com/sassoftware/dpmm), where they are used in the examples.

## Independent check in Python

`checks/recompute.py` and `checks/relations_check.py` recompute, from the synthetic files alone, the measures that `evaluate_synthetic_data.sas` writes to `results_by_run.csv` and `relations_by_run.csv`. Run from the `checks` folder with Python 3, pandas and numpy. Every fidelity and relation measure, the share of defaulters and the exact copies agree with the SAS output to the fifth decimal for every file. The AUC of the logistic regression agrees within 0.001 on 52 of 55 files; the three exceptions are a file with a redundant column, which SAS drops and the script does not, and two dpmm files where SAS warns of quasi-complete separation, so the estimates depend on where the iterations stop. The random forest, the DCR share and the membership inference attack are not recomputed, because they depend on the random seeds of CAS and of PROC SURVEYSELECT. `compare.csv` holds the comparison file by file.

## Notes on the result files

- `bank_results*.csv` and `fairness_*.csv` also contain measures for women and men, computed from `personal_status_sex` with the Statlog labels. The thesis does not use them, because with the corrected coding the sex of the applicant cannot be recovered (`data/README.md`).

- `results/wine_privbayes_check.csv` is the run used in Section 4.5.5 (degrees 1 to 3). `results/wine_privbayes_check_with_degree4.csv` comes from an earlier run of the same program, with the same seed, that also trained degree 4; it finished after the other and is kept because Section 4.5.5 quotes it.
- `results/low_default_results_firth.csv` (from `ld_firth_check.sas`) is superseded by the outputs of `ld_bootstrap_check.sas`, which repeats the same fits with up to 500 iterations.

## Copyright and third-party material

© 2026 Azzurra Di Lenardo. All rights reserved. The programs, synthetic files, results and figures are made available so that the results of the thesis can be checked; please ask before reusing them elsewhere.

The repository also contains material by others, which keeps its own terms:

- **German Credit data** (`data/`, and the synthetic files and results derived from them): Hofmann, H. (1994), *Statlog (German credit data)*, UCI Machine Learning Repository, https://doi.org/10.24432/C5NC77, licensed under CC BY 4.0.
- **dpmm** (`programs/3_dpmm/dpmm_patched.zip`): https://github.com/sassoftware/dpmm, Apache License 2.0. The archive contains the original licence; the only change is described in `programs/3_dpmm/README.md`.
- **SDG – Audit Synthetic Data Utility** (the code of the custom step inside `programs/4_evaluation/audit_step_check.sas`): https://github.com/sassoftware/sas-studio-custom-steps, Apache License 2.0, included unchanged.
- **Wine data** (`data/wine/`): taken from the dpmm repository.
