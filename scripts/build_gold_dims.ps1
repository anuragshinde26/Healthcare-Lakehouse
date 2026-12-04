# File: scripts/build_gold_dims.ps1
# What it does: builds the first two Gold dimension tables with Athena SQL.
#   gold_dim_date        = one row per calendar day, 2007-2011
#   gold_dim_beneficiary = one row per beneficiary and year, with 11 chronic-condition
#                          flags (1 = condition present, 0 = not) and condition_count
# How to use: load athena_helpers.ps1 first, then:  . .\scripts\build_gold_dims.ps1
# Notes: ASSUMPTION - source flag value 1 means "condition present" and 2 means "no"
#   (confirm in the Data User Guide). A flag that is not 1 counts as 0.
#   Re-running drops and rebuilds both tables. SQL is saved to sql/gold/.

$sqlDir = "$repo\sql\gold"
New-Item -ItemType Directory -Force $sqlDir | Out-Null

$dimDate = @"
CREATE TABLE gold_dim_date
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/dim_date/') AS
SELECT
  CAST(date_format(CAST(d AS timestamp), '%Y%m%d') AS integer) AS date_key,
  d AS full_date,
  year(d) AS cal_year,
  quarter(d) AS cal_quarter,
  month(d) AS cal_month,
  date_format(CAST(d AS timestamp), '%M') AS month_name,
  day(d) AS day_of_month,
  day_of_week(d) AS day_of_week,
  day_of_week(d) IN (6,7) AS is_weekend
FROM (SELECT CAST(x AS date) AS d FROM UNNEST(sequence(DATE '2007-01-01', DATE '2011-12-31', INTERVAL '1' DAY)) AS t(x))
"@

$dimBene = @"
CREATE TABLE gold_dim_beneficiary
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/gold/dim_beneficiary/') AS
SELECT t.*,
  (cond_alzheimer + cond_chf + cond_chronic_kidney + cond_cancer + cond_copd + cond_depression
   + cond_diabetes + cond_ischemic_heart + cond_osteoporosis + cond_ra_oa + cond_stroke_tia) AS condition_count
FROM (
  SELECT
    desynpuf_id,
    bene_year,
    sample_id,
    bene_birth_dt,
    bene_death_dt,
    bene_year - year(bene_birth_dt) AS age_in_year,
    bene_sex_ident_cd,
    bene_race_cd,
    bene_esrd_ind,
    sp_state_code,
    bene_county_cd,
    bene_hi_cvrage_tot_mons,
    bene_smi_cvrage_tot_mons,
    bene_hmo_cvrage_tot_mons,
    plan_cvrg_mos_num,
    CASE WHEN sp_alzhdmta = 1 THEN 1 ELSE 0 END AS cond_alzheimer,
    CASE WHEN sp_chf      = 1 THEN 1 ELSE 0 END AS cond_chf,
    CASE WHEN sp_chrnkidn = 1 THEN 1 ELSE 0 END AS cond_chronic_kidney,
    CASE WHEN sp_cncr     = 1 THEN 1 ELSE 0 END AS cond_cancer,
    CASE WHEN sp_copd     = 1 THEN 1 ELSE 0 END AS cond_copd,
    CASE WHEN sp_depressn = 1 THEN 1 ELSE 0 END AS cond_depression,
    CASE WHEN sp_diabetes = 1 THEN 1 ELSE 0 END AS cond_diabetes,
    CASE WHEN sp_ischmcht = 1 THEN 1 ELSE 0 END AS cond_ischemic_heart,
    CASE WHEN sp_osteoprs = 1 THEN 1 ELSE 0 END AS cond_osteoporosis,
    CASE WHEN sp_ra_oa    = 1 THEN 1 ELSE 0 END AS cond_ra_oa,
    CASE WHEN sp_strketia = 1 THEN 1 ELSE 0 END AS cond_stroke_tia,
    medreimb_ip, benres_ip, pppymt_ip,
    medreimb_op, benres_op, pppymt_op,
    medreimb_car, benres_car, pppymt_car
  FROM silver_beneficiary_summary
) t
"@

function Build-GoldTable([string]$name, [string]$sql, [string]$prefix) {
  Query-Athena "DROP TABLE IF EXISTS $name" | Out-Null
  aws s3 rm "s3://$bucket/gold/$prefix/" --recursive --region $region | Out-Null
  ($sql + ";") | Set-Content -Encoding ascii "$sqlDir\$name.sql"
  Write-Host "== $name =="
  Query-Athena $sql
}

Build-GoldTable "gold_dim_date" $dimDate "dim_date"
Build-GoldTable "gold_dim_beneficiary" $dimBene "dim_beneficiary"
