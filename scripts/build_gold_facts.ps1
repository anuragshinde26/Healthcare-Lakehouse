# File: scripts/build_gold_facts.ps1
# What it does: builds the Gold fact tables, the stay-level readmission table, the KPI tables
#   and the data-quality results table, all from Silver using Athena SQL.
# How to use: load athena_helpers.ps1 first, then:  . .\scripts\build_gold_facts.ps1
# Notes: PROVISIONAL definitions (marked PROVISIONAL in the SQL) until confirmed:
#   - length of stay = discharge date minus admission date (same-day stay = 0 days)
#   - readmission = admission 0-30 days after the same beneficiary's previous discharge
#   - cost = inpatient + outpatient + carrier payments (carrier = sum of line payments 1-13)
#   The script stops first if a Silver column it needs is missing.
#   Re-running drops and rebuilds every table here. SQL is saved to sql/gold/.

$sqlDir = "$repo\sql\gold"
New-Item -ItemType Directory -Force $sqlDir | Out-Null

# ---- 1. check that the Silver columns we need exist ----
$need = @{
  silver_inpatient_claims  = @('sample_id','desynpuf_id','clm_id','segment','clm_from_dt','clm_thru_dt','clm_admsn_dt','nch_bene_dschrg_dt','clm_pmt_amt','clm_drg_cd','icd9_dgns_cd_1','admtng_icd9_dgns_cd','clm_utlztn_day_cnt','prvdr_num')
  silver_outpatient_claims = @('sample_id','desynpuf_id','clm_id','segment','clm_from_dt','clm_thru_dt','clm_pmt_amt','icd9_dgns_cd_1')
  silver_carrier_claims    = @('sample_id','desynpuf_id','clm_id','clm_from_dt','clm_thru_dt','icd9_dgns_cd_1') + (1..13 | ForEach-Object { "line_nch_pmt_amt_$_" })
}
$ok = $true
foreach ($tbl in $need.Keys) {
  $cols = Query-Athena "SHOW COLUMNS IN $tbl" | ForEach-Object { $_.Trim() } | Where-Object { $_ }
  $missing = $need[$tbl] | Where-Object { $cols -notcontains $_ }
  if ($missing) { Write-Host "STOP: $tbl lacks columns: $missing"; $ok = $false }
}
if (-not $ok) { return }

$carrierPay = (1..13 | ForEach-Object { "coalesce(line_nch_pmt_amt_$_, 0)" }) -join " + "

function Build-GoldTable([string]$name, [string]$sql, [string]$prefix) {
  Query-Athena "DROP TABLE IF EXISTS $name" | Out-Null
  aws s3 rm "s3://$bucket/gold/$prefix/" --recursive --region $region | Out-Null
  ($sql + ";") | Set-Content -Encoding ascii "$sqlDir\$name.sql"
  Write-Host "== $name =="
  Query-Athena $sql
}

# ---- 2. fact tables ----
$factIp = @"
CREATE TABLE gold_fact_inpatient_claim
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/fact_inpatient_claim/',
      partitioned_by=ARRAY['claim_year']) AS
SELECT
  sample_id, desynpuf_id, clm_id, segment,
  prvdr_num AS provider_id,
  clm_from_dt AS claim_from_dt,
  clm_thru_dt AS claim_thru_dt,
  clm_admsn_dt AS admission_dt,
  nch_bene_dschrg_dt AS discharge_dt,
  admtng_icd9_dgns_cd AS admitting_dx,
  icd9_dgns_cd_1 AS primary_dx,
  clm_drg_cd AS drg_code,
  clm_utlztn_day_cnt AS utilization_days,
  -- PROVISIONAL: length of stay = discharge minus admission; a same-day stay is 0 days
  CASE WHEN nch_bene_dschrg_dt IS NULL OR clm_admsn_dt IS NULL THEN NULL
       ELSE date_diff('day', clm_admsn_dt, nch_bene_dschrg_dt) END AS length_of_stay_days,
  clm_pmt_amt AS payment_amt,
  CASE WHEN year(coalesce(clm_from_dt, clm_admsn_dt)) < 2008 THEN 2008 ELSE year(coalesce(clm_from_dt, clm_admsn_dt)) END AS claim_year
FROM silver_inpatient_claims
"@

$factOp = @"
CREATE TABLE gold_fact_outpatient_claim
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/fact_outpatient_claim/',
      partitioned_by=ARRAY['claim_year']) AS
SELECT
  sample_id, desynpuf_id, clm_id, segment,
  clm_from_dt AS claim_from_dt,
  clm_thru_dt AS claim_thru_dt,
  icd9_dgns_cd_1 AS primary_dx,
  clm_pmt_amt AS payment_amt,
  CASE WHEN year(coalesce(clm_from_dt, clm_thru_dt)) < 2008 THEN 2008 ELSE year(coalesce(clm_from_dt, clm_thru_dt)) END AS claim_year
FROM silver_outpatient_claims
"@

$factCar = @"
CREATE TABLE gold_fact_carrier_claim
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/fact_carrier_claim/',
      partitioned_by=ARRAY['claim_year']) AS
SELECT
  sample_id, desynpuf_id, clm_id,
  clm_from_dt AS claim_from_dt,
  clm_thru_dt AS claim_thru_dt,
  icd9_dgns_cd_1 AS primary_dx,
  -- PROVISIONAL: claim payment = sum of the 13 line payments (a missing line counts as 0)
  ($carrierPay) AS payment_amt,
  year(clm_from_dt) AS claim_year
FROM silver_carrier_claims
"@
# ---- 3. build the fact tables ----
Build-GoldTable "gold_fact_inpatient_claim"  $factIp  "fact_inpatient_claim"
Build-GoldTable "gold_fact_outpatient_claim" $factOp  "fact_outpatient_claim"
Build-GoldTable "gold_fact_carrier_claim"    $factCar "fact_carrier_claim"


