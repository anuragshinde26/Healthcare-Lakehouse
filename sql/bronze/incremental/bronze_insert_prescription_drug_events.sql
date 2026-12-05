-- File: sql/bronze/incremental/bronze_insert_prescription_drug_events.sql
-- What it does: adds every raw sample not yet in bronze_prescription_drug_events; batch_id comes from the sample number, so a second run adds nothing.
INSERT INTO bronze_prescription_drug_events
SELECT
  desynpuf_id,
  pde_id,
  srvc_dt,
  prod_srvc_id,
  qty_dspnsd_num,
  days_suply_num,
  ptnt_pay_amt,
  tot_rx_cst_amt,
  "$path",
  cast(current_timestamp AS timestamp),
  'b' || lpad(cast(sample_id AS varchar), 3, '0'),
  sample_id
FROM raw_prescription_drug_events
WHERE sample_id NOT IN (SELECT DISTINCT sample_id FROM bronze_prescription_drug_events);
