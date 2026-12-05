# Data dictionary (DRAFT - review CHECK lines before submitting)

File: docs/data_dictionary.md
What it does: describes every column of the 5 Silver tables.

Source: CMS DE-SynPUF, Samples 1-3 (2008-2010). Synthetic data.
Column names are the Silver table names (lower case).

## Columns added by the pipeline (all 5 tables)

| Column | Type | Meaning |
|---|---|---|
| source_file | string | Raw CSV file the row came from |
| load_ts | timestamp | When the row was loaded into Bronze |
| batch_id | varchar(4) | Load batch: b001 = Sample 1, b002 = Sample 2, b003 = Sample 3 |

CHECK: Bronze has sample_id, but the Silver column list does not.
batch_id identifies the sample in Silver. Confirm this is intended.

Quarantine tables have the same columns plus rule_id and reason_text
(the first quality rule the row failed). See rules/quality_rules.csv.

Common code notes:
- DESYNPUF_ID is the synthetic beneficiary key. It joins all tables.
- Dates are real dates (cast from YYYYMMDD text). Money is decimal(12,2).
- Diagnosis and procedure codes are ICD-9. Procedure/service codes are HCPCS.

## silver_beneficiary_summary (one row per beneficiary per year)

| Column | Type | Meaning |
|---|---|---|
| desynpuf_id | string | Synthetic beneficiary ID |
| bene_birth_dt | date | Date of birth |
| bene_death_dt | date | Date of death (empty if alive) |
| bene_sex_ident_cd | string | Sex code. 1 = male, 2 = female (CHECK) |
| bene_race_cd | string | Race code: 1 white, 2 black, 3 other, 5 Hispanic (CHECK) |
| bene_esrd_ind | string | End-stage renal disease indicator (Y or 0) (CHECK) |
| sp_state_code | string | State code (SSA coding) |
| bene_county_cd | string | County code (SSA coding) |
| bene_hi_cvrage_tot_mons | int | Months of Medicare Part A coverage in the year |
| bene_smi_cvrage_tot_mons | int | Months of Part B coverage in the year |
| bene_hmo_cvrage_tot_mons | int | Months of HMO coverage in the year |
| plan_cvrg_mos_num | int | Months of Part D plan coverage in the year |
| sp_alzhdmta | int | Chronic condition flag: Alzheimer / dementia |
| sp_chf | int | Chronic condition flag: heart failure |
| sp_chrnkidn | int | Chronic condition flag: chronic kidney disease |
| sp_cncr | int | Chronic condition flag: cancer |
| sp_copd | int | Chronic condition flag: COPD |
| sp_depressn | int | Chronic condition flag: depression |
| sp_diabetes | int | Chronic condition flag: diabetes |
| sp_ischmcht | int | Chronic condition flag: ischemic heart disease |
| sp_osteoprs | int | Chronic condition flag: osteoporosis |
| sp_ra_oa | int | Chronic condition flag: rheumatoid arthritis / osteoarthritis |
| sp_strketia | int | Chronic condition flag: stroke / TIA |
| medreimb_ip | decimal | Medicare inpatient reimbursement for the year |
| benres_ip | decimal | Beneficiary responsibility, inpatient |
| pppymt_ip | decimal | Primary payer reimbursement, inpatient |
| medreimb_op | decimal | Medicare outpatient reimbursement for the year |
| benres_op | decimal | Beneficiary responsibility, outpatient |
| pppymt_op | decimal | Primary payer reimbursement, outpatient |
| medreimb_car | decimal | Medicare carrier reimbursement for the year |
| benres_car | decimal | Beneficiary responsibility, carrier |
| pppymt_car | decimal | Primary payer reimbursement, carrier |
| bene_year | int | Year of the beneficiary file (2008, 2009 or 2010) |

CHECK: chronic condition flags: 1 = present, 2 = no (assumption used in
all KPIs; confirm in the Data User Guide).

## silver_inpatient_claims (one row per claim segment)

| Column | Type | Meaning |
|---|---|---|
| desynpuf_id | string | Synthetic beneficiary ID |
| clm_id | string | Claim ID |
| segment | string | Claim segment number (a claim can have several) |
| clm_from_dt | date | Claim start date |
| clm_thru_dt | date | Claim end date |
| prvdr_num | string | Provider (hospital) number |
| clm_pmt_amt | decimal | Amount Medicare paid for the claim |
| nch_prmry_pyr_clm_pd_amt | decimal | Amount paid by a primary payer other than Medicare |
| at_physn_npi | string | Attending physician ID |
| op_physn_npi | string | Operating physician ID |
| ot_physn_npi | string | Other physician ID |
| clm_admsn_dt | date | Admission date (used to build stays) |
| admtng_icd9_dgns_cd | string | Admitting diagnosis code |
| clm_pass_thru_per_diem_amt | decimal | Pass-through per diem amount |
| nch_bene_ip_ddctbl_amt | decimal | Inpatient deductible paid by the beneficiary |
| nch_bene_pta_coinsrnc_lblty_am | decimal | Part A coinsurance liability |
| nch_bene_blood_ddctbl_lblty_am | decimal | Blood deductible liability |
| clm_utlztn_day_cnt | int | Utilization days in the claim (file's own stay length) |
| nch_bene_dschrg_dt | date | Discharge date (used to build stays) |
| clm_drg_cd | string | Diagnosis related group code |
| icd9_dgns_cd_1 .. _10 | string | Diagnosis codes 1 to 10 (_1 is the principal) |
| icd9_prcdr_cd_1 .. _6 | string | ICD-9 procedure codes 1 to 6 |
| hcpcs_cd_1 .. _45 | string | HCPCS service codes 1 to 45 |

## silver_outpatient_claims (one row per claim segment)

| Column | Type | Meaning |
|---|---|---|
| desynpuf_id | string | Synthetic beneficiary ID |
| clm_id | string | Claim ID |
| segment | string | Claim segment number |
| clm_from_dt | date | Claim start date |
| clm_thru_dt | date | Claim end date |
| prvdr_num | string | Provider number |
| clm_pmt_amt | decimal | Amount Medicare paid |
| nch_prmry_pyr_clm_pd_amt | decimal | Amount paid by another primary payer |
| at_physn_npi | string | Attending physician ID |
| op_physn_npi | string | Operating physician ID |
| ot_physn_npi | string | Other physician ID |
| nch_bene_blood_ddctbl_lblty_am | decimal | Blood deductible liability |
| icd9_dgns_cd_1 .. _10 | string | Diagnosis codes 1 to 10 |
| icd9_prcdr_cd_1 .. _6 | string | ICD-9 procedure codes 1 to 6 |
| nch_bene_ptb_ddctbl_amt | decimal | Part B deductible paid by the beneficiary |
| nch_bene_ptb_coinsrnc_amt | decimal | Part B coinsurance paid by the beneficiary |
| admtng_icd9_dgns_cd | string | Admitting diagnosis code |
| hcpcs_cd_1 .. _45 | string | HCPCS service codes 1 to 45 |

## silver_prescription_drug_events (one row per prescription fill)

| Column | Type | Meaning |
|---|---|---|
| desynpuf_id | string | Synthetic beneficiary ID |
| pde_id | string | Prescription drug event ID |
| srvc_dt | date | Date the drug was dispensed |
| prod_srvc_id | string | Drug product code (NDC) |
| qty_dspnsd_num | decimal(12,3) | Quantity dispensed |
| days_suply_num | int | Days of supply |
| ptnt_pay_amt | decimal | Amount the patient paid |
| tot_rx_cst_amt | decimal | Total prescription cost |

## silver_carrier_claims (one row per claim, up to 13 service lines)

| Column | Type | Meaning |
|---|---|---|
| desynpuf_id | string | Synthetic beneficiary ID |
| clm_id | string | Claim ID |
| clm_from_dt | date | Claim start date |
| clm_thru_dt | date | Claim end date |
| icd9_dgns_cd_1 .. _8 | string | Claim diagnosis codes 1 to 8 |
| prf_physn_npi_1 .. _13 | string | Performing physician ID per line |
| tax_num_1 .. _13 | string | Provider tax number per line |
| hcpcs_cd_1 .. _13 | string | HCPCS service code per line |
| line_nch_pmt_amt_1 .. _13 | decimal | Medicare payment per line (summed for claim cost) |
| line_bene_ptb_ddctbl_amt_1 .. _13 | decimal | Part B deductible per line |
| line_bene_prmry_pyr_pd_amt_1 .. _13 | decimal | Primary payer paid per line |
| line_coinsrnc_amt_1 .. _13 | decimal | Coinsurance per line |
| line_alowd_chrg_amt_1 .. _13 | decimal | Allowed charge per line |
| line_prcsg_ind_cd_1 .. _13 | string | Processing indicator per line |
| line_icd9_dgns_cd_1 .. _13 | string | Line diagnosis code per line |

CHECK: confirm in the Data User Guide that the line payment columns are
what gold_fact_carrier_claim sums for cost (see docs/gold_schema.md).

## Quality rules touching these columns

See rules/quality_rules.csv (21 rules, all severity reject). Each
failing row goes to quarantine_<table> with rule_id and reason_text.
