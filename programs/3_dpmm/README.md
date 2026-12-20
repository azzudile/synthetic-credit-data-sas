# dpmm through PROC PYTHON

dpmm (https://github.com/sassoftware/dpmm, version 0.2.0, Apache License 2.0) is installed into `pylib/` by `dpmm_step0.sas`, from `dpmm_patched.zip`. The patch changes one file, `models/base/mbi/graphical_model.py`: records are generated group by group with `groupby().indices` instead of `groupby().apply()`, because pandas 3 no longer passes the grouping columns to `apply`. Nothing else is changed.

Packages installed with it (no dependencies resolved by pip):

| Package | Version |
|---|---|
| dpmm | 0.2.0 (patched) |
| networkx | 2.8.8 |
| disjoint-set | 0.7.4 |
| opendp | 0.12.1 |
| tqdm | 4.70.1 |
| deprecated | 3.0.1 |
| wrapt | 2.5.2 |

numpy, pandas, scipy and scikit-learn are those of the Python of SAS Data and AI Studio (Python 3.12, pandas 3). Reset the SAS session after `dpmm_step0.sas` and before each program that imports dpmm.
