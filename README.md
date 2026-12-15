# Synthetic credit data in SAS

> **Work in progress.** The folder structure is in place. Programs, data and results will be added when the experiments are finished.

This repository goes with the MSc thesis *Evaluating privacy-preserving synthetic credit data: SMOTE, TABULARGAN and epsilon-differentially private generators in SAS Data & AI Studio and SAS Data Maker*. The thesis is by Azzurra Di Lenardo for the MSc in Applied Data Science for Banking and Finance at Università Cattolica del Sacro Cuore, supervised by Prof. Remotti.

The thesis compares several ways of producing synthetic copies of a small credit table, the German Credit data. The comparison asks three questions:

- whether a scorecard trained on synthetic records ranks and calibrates like one trained on real records;
- whether the synthetic records keep the relations between variables;
- how much they reveal about the people in the training data.

Everything here was run in SAS. The repository holds the programs, the training files, the synthetic files and the results, so that every table and figure in Chapter 4 can be traced back to the program that produced it.

## Environment

| Component | Version |
|---|---|
| SAS Data and AI Studio | 2026.09 |
| SAS Data Maker | API 0.145.3, App 0.225.4, Synth 0.59.16 |
| Python packages (PROC PYTHON) | listed in `programs/3_dpmm/README.md` *(to be added)* |

## Structure

```
config/          paths.sas: the only file to edit before running anything
data/            real training and test sets, reduced low-default sets, diagnostic variants
programs/
  1_smote/       SMOTE runs in SAS Data and AI Studio
  2_tabulargan/  TABULARGAN tuning and batch jobs
  3_dpmm/        dpmm generators through PROC PYTHON
  4_evaluation/  evaluation of every synthetic file against the real test set
data_maker/      settings of each Data Maker version (model, epsilon, bins, parents, seed, date)
synthetic/       synthetic files: full training set, low-default sets, diagnostic runs
results/         CSV outputs of the evaluation programs
figures/         figures in Chapter 4 and the Python scripts that draw them
```

## How to run

1. Copy the repository to the SAS Data and AI Studio file system.
2. Set `root` in `config/paths.sas`.
3. Run the generators in `programs/1_smote`, `2_tabulargan` and `3_dpmm`. Data Maker files are made in the Data Maker interface with the settings in `data_maker/`.
4. Run the programs in `programs/4_evaluation`. They skip any synthetic file that is missing.

*(Detailed run order to be added.)*

## Data

German Credit data. *(Source, licence and citation to be added.)*

## Licence

*(To be decided.)*
