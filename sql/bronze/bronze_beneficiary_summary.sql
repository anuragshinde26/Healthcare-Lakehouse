-- File: sql/bronze/bronze_beneficiary_summary.sql
-- What it does: builds the Bronze table. Copies the raw CSV into Parquet, all columns kept as text, plus source_file, load_ts, batch_id and sample_id. Sample 1 uses CTAS; Samples 2 and 3 are added with INSERT INTO.

-- Bronze for beneficiary_summary: raw CSV -> Parquet, every column kept as text.
-- Sample 1, batch b001, created with CTAS. For Samples 2 and 3, run the INSERT version below.
CREATE TABLE bronze_beneficiary_summary
WITH (format='PARQUET', parquet_compression='SNAPPY',
      external_location='s3://healthcare-lakehouse-anurag-4821/bronze/beneficiary_summary/',
      partitioned_by=ARRAY['sample_id'])
AS SELECT
  desynpuf_id,
  bene_birth_dt,
  bene_death_dt,
  bene_sex_ident_cd,
  bene_race_cd,
  bene_esrd_ind,
  sp_state_code,
  bene_county_cd,
  bene_hi_cvrage_tot_mons,
  bene_smi_cvrage_tot_mons,
  bene_hmo_cvrage_tot_mons,
  plan_cvrg_mos_num,
  sp_alzhdmta,
  sp_chf,
  sp_chrnkidn,
  sp_cncr,
  sp_copd,
  sp_depressn,
  sp_diabetes,
  sp_ischmcht,
  sp_osteoprs,
  sp_ra_oa,
  sp_strketia,
  medreimb_ip,
  benres_ip,
  pppymt_ip,
  medreimb_op,
  benres_op,
  pppymt_op,
  medreimb_car,
  benres_car,
  pppymt_car,
  "$path" AS source_file,
  cast(current_timestamp AS timestamp) AS load_ts,
  'b001' AS batch_id,
  sample_id
FROM raw_beneficiary_summary
WHERE sample_id = 1;

-- Later samples (change batch_id and sample_id, run once per sample):
-- INSERT INTO bronze_beneficiary_summary SELECT <same column list>, "$path", cast(current_timestamp AS timestamp), 'b002', sample_id FROM raw_beneficiary_summary WHERE sample_id = 2;

