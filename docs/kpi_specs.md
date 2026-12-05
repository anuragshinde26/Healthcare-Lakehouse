# KPI specifications (Gold layer)

Status: written by Anurag as project lead. Raj to review. Definitions marked (assumption) are open to change.
Source: Silver tables built from CMS DE-SynPUF Samples 1-3 (synthetic data; KPIs show the method, not clinical findings).

## KPI 1: 30-day readmission rate
- Purpose: share of inpatient stays that follow the same beneficiary's previous discharge by 0 to 30 days.
- Source tables: gold_fact_inpatient_claim, then gold_inpatient_stay_flags (one row per stay).
- Stay: all inpatient claim rows with the same sample_id, desynpuf_id and admission date are merged into one stay; the discharge date is the latest of them.
- Formula: readmission_rate = readmissions / stays. A stay is a readmission when date_diff(day, previous discharge, admission) is between 0 and 30. The previous discharge is the discharge of the same beneficiary's stay with the earlier admission date, within the same sample.
- Headline rate: readmission_rate_excl_same_day, which does not count a gap of 0 days (probably a transfer). The rate including them is also reported.
- Edge cases:
  - Same-day gap (0 days): excluded from the headline rate, shown separately.
  - Deaths: no stay starts after the death date and very few include it, so no special handling is applied.
  - Window edges: the first stay of each beneficiary in the data has no previous discharge and cannot be a readmission. Stays from 2008 therefore have less history than later ones.
  - Rows with a missing admission date are rejected in Silver (rule IP_002) and are not counted.
- Output columns (gold_kpi_readmission): sample_id, admission_year, stays, readmissions, readmission_rate, same_day_readmissions, readmissions_excl_same_day, readmission_rate_excl_same_day.

## KPI 2: length of stay
- Purpose: average number of days per inpatient claim, by year and primary diagnosis group.
- Source table: gold_fact_inpatient_claim.
- Formula: length_of_stay_days = discharge date minus admission date; a same-day stay is 0 days. dx_group = first 3 characters of the primary ICD-9 diagnosis code.
- Check: equals the file's own utilization day count for about 94.6 percent of sample 1 stays.
- Edge cases: claims with a missing discharge date have no length of stay and are left out of the average (reported as stays versus stays_with_los).
- Output columns (gold_kpi_length_of_stay): sample_id, admission_year, dx_group, stays, stays_with_los, avg_los_days, max_los_days.

## KPI 3: cost by number of chronic conditions
- Purpose: average yearly payments per beneficiary, grouped by how many of the 11 chronic conditions they have.
- Source tables: gold_dim_beneficiary and the three fact tables.
- Chronic conditions: 11 flags in the beneficiary file; the value 1 means the condition is present and 2 means not (assumption, to be confirmed in the Data User Guide). condition_count is the number of flags equal to 1.
- Payments: inpatient claim payment + outpatient claim payment + carrier claim payment, where a carrier claim payment is the sum of its 13 line payments; claims are assigned to the year of their start date. Beneficiaries with no claims count with 0.
- Formula: avg_payment_per_beneficiary = total_payment / beneficiaries, per sample, year and condition_count.
- Edge cases: payments of drug events are not included. Rejected claims (see rules) are not included.
- Output columns (gold_kpi_cost_by_condition_count): sample_id, bene_year, condition_count, beneficiaries, inpatient_payment, outpatient_payment, carrier_payment, total_payment, avg_payment_per_beneficiary.

## Data quality results
- Table gold_dq_results: per table, sample and rule: rows_failed, rows_checked and pct_failed. The rule text comes from the quarantine tables, whose rows keep their rule_id and reason_text.

## Date window rule and year assignment (updated)
- A claim is rejected only if it lies entirely outside 2008-2010 or has no usable date. Its start falls back to the admission date (inpatient) or the end date (outpatient), and its end falls back to the discharge date or the start date. This keeps stays that begin in 2007 and end in 2008.
- Claims are assigned to the year in which they start; starts before 2008 are assigned to 2008 (the first year of the window).
- The readmission and length-of-stay KPIs report admission years 2008-2010 only. Stays admitted in 2007 stay in the data as the previous stay of later admissions.
