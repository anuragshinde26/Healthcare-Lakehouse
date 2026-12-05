> File: docs/gold_schema.md
> What it is: every Gold table with its grain, columns and types (generated from the Athena catalog) and example queries. Athena database: lakehouse.

The data is synthetic (CMS DE-SynPUF). KPI definitions are in docs/kpi_specs.md. A beneficiary is identified by sample_id plus desynpuf_id.

## gold_dim_beneficiary
Grain: one row per beneficiary and year (sample_id, desynpuf_id, bene_year). Has 11 chronic-condition flags (1 = present) and condition_count.

| column | type |
|---|---|
| desynpuf_id | varchar |
| bene_year | integer |
| sample_id | integer |
| bene_birth_dt | date |
| bene_death_dt | date |
| age_in_year | bigint |
| bene_sex_ident_cd | varchar |
| bene_race_cd | varchar |
| bene_esrd_ind | varchar |
| sp_state_code | varchar |
| bene_county_cd | varchar |
| bene_hi_cvrage_tot_mons | integer |
| bene_smi_cvrage_tot_mons | integer |
| bene_hmo_cvrage_tot_mons | integer |
| plan_cvrg_mos_num | integer |
| cond_alzheimer | integer |
| cond_chf | integer |
| cond_chronic_kidney | integer |
| cond_cancer | integer |
| cond_copd | integer |
| cond_depression | integer |
| cond_diabetes | integer |
| cond_ischemic_heart | integer |
| cond_osteoporosis | integer |
| cond_ra_oa | integer |
| cond_stroke_tia | integer |
| medreimb_ip | decimal(12,2) |
| benres_ip | decimal(12,2) |
| pppymt_ip | decimal(12,2) |
| medreimb_op | decimal(12,2) |
| benres_op | decimal(12,2) |
| pppymt_op | decimal(12,2) |
| medreimb_car | decimal(12,2) |
| benres_car | decimal(12,2) |
| pppymt_car | decimal(12,2) |
| condition_count | integer |

## gold_dim_date
Grain: one row per calendar day, 2007-2011.

| column | type |
|---|---|
| date_key | integer |
| full_date | date |
| cal_year | bigint |
| cal_quarter | bigint |
| cal_month | bigint |
| month_name | varchar |
| day_of_month | bigint |
| day_of_week | bigint |
| is_weekend | boolean |

## gold_dq_results
Grain: one row per table, sample and failed rule (rule NONE = no rows failed). For the data-quality page.

| column | type |
|---|---|
| table_name | varchar(24) |
| sample_id | integer |
| rule_id | varchar(7) |
| reason_text | varchar(60) |
| rows_failed | bigint |
| rows_checked | bigint |
| pct_failed | double |

## gold_fact_carrier_claim
Grain: one row per carrier claim. payment_amt is the sum of the 13 line payments. Partitioned by claim_year.

| column | type |
|---|---|
| sample_id | integer |
| desynpuf_id | varchar |
| clm_id | varchar |
| claim_from_dt | date |
| claim_thru_dt | date |
| primary_dx | varchar |
| payment_amt | decimal(24,2) |
| claim_year | bigint |

## gold_fact_inpatient_claim
Grain: one row per inpatient claim. length_of_stay_days = discharge minus admission. Partitioned by claim_year.

| column | type |
|---|---|
| sample_id | integer |
| desynpuf_id | varchar |
| clm_id | varchar |
| segment | varchar |
| provider_id | varchar |
| claim_from_dt | date |
| claim_thru_dt | date |
| admission_dt | date |
| discharge_dt | date |
| admitting_dx | varchar |
| primary_dx | varchar |
| drg_code | varchar |
| utilization_days | integer |
| length_of_stay_days | bigint |
| payment_amt | decimal(12,2) |
| claim_year | bigint |

## gold_fact_outpatient_claim
Grain: one row per outpatient claim. Partitioned by claim_year.

| column | type |
|---|---|
| sample_id | integer |
| desynpuf_id | varchar |
| clm_id | varchar |
| segment | varchar |
| claim_from_dt | date |
| claim_thru_dt | date |
| primary_dx | varchar |
| payment_amt | decimal(12,2) |
| claim_year | bigint |

## gold_inpatient_stay_flags
Grain: one row per stay (claims of one beneficiary with the same admission date are merged). Holds previous discharge, gap in days and the readmission flags.

| column | type |
|---|---|
| sample_id | integer |
| desynpuf_id | varchar |
| clm_id | varchar |
| segment | varchar |
| admission_dt | date |
| discharge_dt | date |
| admission_year | bigint |
| prev_discharge_dt | date |
| gap_days | bigint |
| is_readmission | integer |
| is_same_day | integer |

## gold_kpi_cost_by_condition_count
Grain: one row per sample, year and condition count. Payments are inpatient + outpatient + carrier.

| column | type |
|---|---|
| sample_id | integer |
| bene_year | integer |
| condition_count | integer |
| beneficiaries | bigint |
| inpatient_payment | decimal(38,2) |
| outpatient_payment | decimal(38,2) |
| carrier_payment | decimal(38,2) |
| total_payment | decimal(38,2) |
| avg_payment_per_beneficiary | decimal(38,2) |

## gold_kpi_length_of_stay
Grain: one row per sample, admission year and 3-character diagnosis group.

| column | type |
|---|---|
| sample_id | integer |
| admission_year | bigint |
| dx_group | varchar |
| stays | bigint |
| stays_with_los | bigint |
| avg_los_days | double |
| max_los_days | bigint |

## gold_kpi_readmission
Grain: one row per sample and admission year. Headline rate: readmission_rate_excl_same_day.

| column | type |
|---|---|
| sample_id | integer |
| admission_year | bigint |
| stays | bigint |
| readmissions | bigint |
| readmission_rate | double |
| same_day_readmissions | bigint |
| readmissions_excl_same_day | bigint |
| readmission_rate_excl_same_day | double |

## Example queries

Readmission rate by year:

    SELECT sample_id, admission_year, stays, readmissions, readmission_rate_excl_same_day
    FROM gold_kpi_readmission ORDER BY 1, 2;

Average cost by number of chronic conditions:

    SELECT bene_year, condition_count, beneficiaries, avg_payment_per_beneficiary
    FROM gold_kpi_cost_by_condition_count WHERE sample_id = 1 ORDER BY 1, 2;

Rows failing each quality rule:

    SELECT table_name, rule_id, reason_text, sum(rows_failed) AS rows_failed
    FROM gold_dq_results GROUP BY 1, 2, 3 ORDER BY 1, 2;

Star join: inpatient claims by the beneficiary's condition count:

    SELECT b.condition_count, count(*) AS claims, round(avg(f.payment_amt), 2) AS avg_payment
    FROM gold_fact_inpatient_claim f
    JOIN gold_dim_beneficiary b
      ON f.sample_id = b.sample_id AND f.desynpuf_id = b.desynpuf_id AND f.claim_year = b.bene_year
    GROUP BY 1 ORDER BY 1;
