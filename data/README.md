# Data

| File | Content |
|---|---|
| `german_credit_train.csv` | 700 training records of the German Credit data (210 defaulters) |
| `german_credit_test.csv` | 300 test records (90 defaulters); no generator ever reads this file |
| `german_credit_train_bad.csv` | the 210 defaulters of the training set, input of SMOTE in Data Maker |
| `german_credit_train_nonumeric.csv` | training set without the three numerical variables (MST test, Section 4.5.6) |
| `german_credit_train_nonumeric_proplast.csv` | as above, with property as the last column |
| `german_credit_train_agelast.csv` | training set with age as the last column |
| `german_credit_train_six.csv` | six categorical columns that hold three strong pairs |
| `german_credit_train_alltext.csv` | every column as text, numerical variables in the fixed bins of Section 3.7.1 |
| `wine/` | wine data of the dpmm repository (5,197 training and 1,300 test wines) and their bounds |

Source: Hofmann, H. (1994). *Statlog (German credit data)* [Data set]. UCI Machine Learning Repository. https://doi.org/10.24432/C5NC77 (CC BY 4.0).

## Labels of the categories

The files keep the labels of the Statlog code table. Grömping (2019) showed that this table is wrong for eight variables; the values are right, only their meaning is mixed up. The thesis uses the corrected meanings, which are, for the labels found in these files:

| Variable | Label in the files | Correct meaning |
|---|---|---|
| checking_account | lt_0_DM | no checking account |
| | 0_to_200_DM | less than 0 DM |
| | ge_200_DM_or_salary | 0 to less than 200 DM |
| | no_checking_account | 200 DM or more, or salary for at least a year |
| credit_history | no_credits_or_all_paid | delay in paying off in the past |
| | all_paid_this_bank | critical account, other credits elsewhere |
| | existing_paid_duly | no credits taken, or all paid back duly |
| | past_delays | existing credits paid back duly till now |
| | critical_or_other_credits | all credits at this bank paid back duly |
| purpose | car_new / car_used / furniture_equipment / radio_tv / domestic_appliances / repairs / education / retraining / business / others | others / car new / car used / furniture or equipment / radio or TV / domestic appliances / repairs / vacation / retraining / business |
| savings_account | lt_100 / 100_to_500 / 500_to_1000 / ge_1000 / unknown_or_none | unknown or no savings / less than 100 DM / 100 to less than 500 DM / 500 to less than 1,000 DM / 1,000 DM or more |
| personal_status_sex | male_divorced_separated | male, divorced or separated |
| | female_div_sep_married | female non-single, or male single (sex cannot be recovered) |
| | male_single | male, married or widowed |
| | male_married_widowed | female, single |
| property | real_estate / savings_agreement_life_insurance / car_or_other / unknown_or_none | unknown or no property / car or other / building society savings or life insurance / real estate |
| housing | for_free / own / rent | own / rent / for free |
| foreign_worker | no / yes | yes / no (the values are swapped) |

Grömping, U. (2019). *South German credit data: Correcting a widely used data set* (Reports in Mathematics, Physics and Chemistry, Report 4/2019). Department II, Beuth University of Applied Sciences Berlin. https://www1.beuth-hochschule.de/FB_II/reports/Report-2019-004.pdf
