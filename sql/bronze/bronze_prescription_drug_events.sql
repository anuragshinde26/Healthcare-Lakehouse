-- File: sql/bronze/bronze_prescription_drug_events.sql
-- What it does: builds the Bronze table. Copies the raw CSV into Parquet, all columns kept as text, plus source_file, load_ts, batch_id and sample_id. Sample 1 uses CTAS; Samples 2 and 3 are added with INSERT INTO.

-- Bronze for prescription_drug_events: raw CSV -> Parquet, every column kept as text.
-- Sample 1, batch b001, created with CTAS. For Samples 2 and 3, run the INSERT version below.
CREATE TABLE bronze_prescription_drug_events
WITH (format='PARQUET', parquet_compression='SNAPPY',
      external_location='s3://healthcare-lakehouse-anurag-4821/bronze/prescription_drug_events/',
      partitioned_by=ARRAY['sample_id'])
AS SELECT
  desynpuf_id,
  pde_id,
  srvc_dt,
  prod_srvc_id,
  qty_dspnsd_num,
  days_suply_num,
  ptnt_pay_amt,
  tot_rx_cst_amt,
  "$path" AS source_file,
  cast(current_timestamp AS timestamp) AS load_ts,
  'b001' AS batch_id,
  sample_id
FROM raw_prescription_drug_events
WHERE sample_id = 1;

-- Later samples (change batch_id and sample_id, run once per sample):
-- INSERT INTO bronze_prescription_drug_events SELECT <same column list>, "$path", cast(current_timestamp AS timestamp), 'b002', sample_id FROM raw_prescription_drug_events WHERE sample_id = 2;

