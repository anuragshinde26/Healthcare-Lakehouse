# File: scripts/build_gold_kpis.ps1
# What it does: builds the stay-level readmission table, the three KPI tables and the
#   data-quality results table in Gold, from the Gold fact tables and Silver/quarantine tables.
# How to use: run scripts/build_gold_facts.ps1 first, then:  . .\scripts\build_gold_kpis.ps1
# Notes: PROVISIONAL definitions (marked PROVISIONAL in the SQL) until confirmed:
#   - readmission = admission 0-30 days after the same beneficiary's previous discharge
#   - same-day gaps are shown separately so the rate can be reported with or without them
#   - cost = inpatient + outpatient + carrier payments per beneficiary-year
#   Re-running drops and rebuilds every table here. SQL is saved to sql/gold/.

$sqlDir = "$repo\sql\gold"
New-Item -ItemType Directory -Force $sqlDir | Out-Null

function Build-GoldTable([string]$name, [string]$sql, [string]$prefix) {
  Query-Athena "DROP TABLE IF EXISTS $name" | Out-Null
  aws s3 rm "s3://$bucket/gold/$prefix/" --recursive --region $region | Out-Null
  ($sql + ";") | Set-Content -Encoding ascii "$sqlDir\$name.sql"
  Write-Host "== $name =="
  Query-Athena $sql
}

$stayFlags = @"
CREATE TABLE gold_inpatient_stay_flags
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/inpatient_stay_flags/') AS
SELECT s.*,
  date_diff('day', prev_discharge_dt, admission_dt) AS gap_days,
  CASE WHEN prev_discharge_dt IS NOT NULL
        AND date_diff('day', prev_discharge_dt, admission_dt) BETWEEN 0 AND 30 THEN 1 ELSE 0 END AS is_readmission,
  CASE WHEN prev_discharge_dt IS NOT NULL
        AND date_diff('day', prev_discharge_dt, admission_dt) = 0 THEN 1 ELSE 0 END AS is_same_day
FROM (
  SELECT sample_id, desynpuf_id, clm_id, segment, admission_dt, discharge_dt,
         year(admission_dt) AS admission_year,
         lag(discharge_dt) OVER (PARTITION BY sample_id, desynpuf_id
                                 ORDER BY admission_dt, discharge_dt, clm_id) AS prev_discharge_dt
  FROM (SELECT sample_id, desynpuf_id, min(clm_id) AS clm_id, min(segment) AS segment, admission_dt, max(discharge_dt) AS discharge_dt FROM gold_fact_inpatient_claim WHERE admission_dt IS NOT NULL GROUP BY sample_id, desynpuf_id, admission_dt) m
) s
"@

$kpiReadmit = @"
CREATE TABLE gold_kpi_readmission
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/kpi_readmission/') AS
SELECT sample_id, admission_year,
  count(*) AS stays,
  sum(is_readmission) AS readmissions,
  round(1.0 * sum(is_readmission) / count(*), 4) AS readmission_rate,
  sum(is_readmission * is_same_day) AS same_day_readmissions,
  sum(is_readmission) - sum(is_readmission * is_same_day) AS readmissions_excl_same_day,
  round(1.0 * (sum(is_readmission) - sum(is_readmission * is_same_day)) / count(*), 4) AS readmission_rate_excl_same_day
FROM gold_inpatient_stay_flags
WHERE admission_year BETWEEN 2008 AND 2010
GROUP BY sample_id, admission_year
"@

$kpiLos = @"
CREATE TABLE gold_kpi_length_of_stay
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/kpi_length_of_stay/') AS
SELECT sample_id,
  year(admission_dt) AS admission_year,
  substr(primary_dx, 1, 3) AS dx_group,
  count(*) AS stays,
  count(length_of_stay_days) AS stays_with_los,
  round(avg(length_of_stay_days), 2) AS avg_los_days,
  max(length_of_stay_days) AS max_los_days
FROM gold_fact_inpatient_claim
WHERE year(admission_dt) BETWEEN 2008 AND 2010
GROUP BY sample_id, year(admission_dt), substr(primary_dx, 1, 3)
"@

$kpiCost = @"
CREATE TABLE gold_kpi_cost_by_condition_count
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/kpi_cost_by_condition_count/') AS
WITH ip  AS (SELECT sample_id, desynpuf_id, claim_year, sum(payment_amt) AS amt FROM gold_fact_inpatient_claim  GROUP BY 1,2,3),
     op  AS (SELECT sample_id, desynpuf_id, claim_year, sum(payment_amt) AS amt FROM gold_fact_outpatient_claim GROUP BY 1,2,3),
     car AS (SELECT sample_id, desynpuf_id, claim_year, sum(payment_amt) AS amt FROM gold_fact_carrier_claim    GROUP BY 1,2,3)
SELECT b.sample_id, b.bene_year, b.condition_count,
  count(*) AS beneficiaries,
  sum(coalesce(ip.amt, 0))  AS inpatient_payment,
  sum(coalesce(op.amt, 0))  AS outpatient_payment,
  sum(coalesce(car.amt, 0)) AS carrier_payment,
  sum(coalesce(ip.amt, 0) + coalesce(op.amt, 0) + coalesce(car.amt, 0)) AS total_payment,
  round(sum(coalesce(ip.amt, 0) + coalesce(op.amt, 0) + coalesce(car.amt, 0)) / count(*), 2) AS avg_payment_per_beneficiary
FROM gold_dim_beneficiary b
LEFT JOIN ip  ON b.sample_id = ip.sample_id  AND b.desynpuf_id = ip.desynpuf_id  AND b.bene_year = ip.claim_year
LEFT JOIN op  ON b.sample_id = op.sample_id  AND b.desynpuf_id = op.desynpuf_id  AND b.bene_year = op.claim_year
LEFT JOIN car ON b.sample_id = car.sample_id AND b.desynpuf_id = car.desynpuf_id AND b.bene_year = car.claim_year
GROUP BY b.sample_id, b.bene_year, b.condition_count
"@

$qUnion = ($tables | ForEach-Object { "SELECT '$_' AS table_name, sample_id, rule_id, reason_text, count(*) AS rows_failed FROM quarantine_$_ GROUP BY sample_id, rule_id, reason_text" }) -join "`nUNION ALL`n"
$bUnion = ($tables | ForEach-Object { "SELECT '$_' AS table_name, sample_id, count(*) AS rows_checked FROM bronze_$_ GROUP BY sample_id" }) -join "`nUNION ALL`n"
$dqResults = @"
CREATE TABLE gold_dq_results
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/dq_results/') AS
SELECT b.table_name, b.sample_id,
  coalesce(q.rule_id, 'NONE') AS rule_id,
  coalesce(q.reason_text, 'no rows failed') AS reason_text,
  coalesce(q.rows_failed, 0) AS rows_failed,
  b.rows_checked,
  round(100.0 * coalesce(q.rows_failed, 0) / b.rows_checked, 4) AS pct_failed
FROM ($bUnion) b
LEFT JOIN ($qUnion) q
  ON b.table_name = q.table_name AND b.sample_id = q.sample_id
"@

Build-GoldTable "gold_inpatient_stay_flags"  $stayFlags  "inpatient_stay_flags"
Build-GoldTable "gold_kpi_readmission"       $kpiReadmit "kpi_readmission"
Build-GoldTable "gold_kpi_length_of_stay"    $kpiLos     "kpi_length_of_stay"
Build-GoldTable "gold_kpi_cost_by_condition_count" $kpiCost "kpi_cost_by_condition_count"
Build-GoldTable "gold_dq_results"            $dqResults  "dq_results"

