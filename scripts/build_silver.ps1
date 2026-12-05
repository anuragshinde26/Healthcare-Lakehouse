# File: scripts/build_silver.ps1
# What it does: builds the Silver layer from Bronze for each table, using Athena SQL.
#   - Build-Silver <table>: reads the Bronze columns, casts types (dates, amounts, counts),
#     removes duplicates (key includes sample_id), applies the quality rules (one rule_id +
#     reason per failing row), then creates two tables:
#       silver_<table>      = rows that passed every rule
#       quarantine_<table>  = rows that failed, with rule_id and reason_text
#   - Prove-Silver <table>: checks silver + quarantine + removed duplicates = bronze rows
# How to use: load athena_helpers.ps1 first, then:
#   . .\scripts\build_silver.ps1
#   Build-Silver "inpatient_claims" ; Prove-Silver "inpatient_claims"
# Notes: the rules in $cfg are DRAFT placeholders; they will be replaced by the final
#   quality_rules.csv from Raj. Re-running a table drops and rebuilds its Silver and
#   quarantine data. The generated SQL is saved to sql/silver/.

# scripts/build_silver.ps1 - run after athena_helpers.ps1
$intCols = 'clm_utlztn_day_cnt','bene_hi_cvrage_tot_mons','bene_smi_cvrage_tot_mons',
           'bene_hmo_cvrage_tot_mons','plan_cvrg_mos_num','days_suply_num'
function Cast-Expr([string]$col) {
  if ($col -in 'source_file','load_ts','batch_id') { return $col }
  if ($col -match '_dt(_[0-9]+)?$')                          { return "CAST(try(date_parse(nullif(trim($col),''),'%Y%m%d')) AS date)" }
  if ($col -match '_amt(_[0-9]+)?$|_am$|^(medreimb|benres|pppymt)_') { return "try_cast(nullif(trim($col),'') AS decimal(12,2))" }
  if ($col -eq 'qty_dspnsd_num')                   { return "try_cast(nullif(trim($col),'') AS decimal(12,3))" }
  if ($col -in $intCols -or $col -match '^sp_(alzhdmta|chf|chrnkidn|cncr|copd|depressn|diabetes|ischmcht|osteoprs|ra_oa|strketia)$') {
                                                     return "try_cast(nullif(trim($col),'') AS integer)" }
  return "nullif(trim($col),'')"
}
function D([string]$c)       { "try(date_parse(nullif(trim($c),''),'%Y%m%d'))" }
function Miss([string]$c)    { "nullif(trim($c),'') IS NULL" }
function BadAmt([string]$c)  { "(nullif(trim($c),'') IS NOT NULL AND coalesce(try_cast(trim($c) AS decimal(12,2)),-1) < 0)" }
function BadRange([string]$c){ "coalesce(CAST($(D $c) AS date) NOT BETWEEN DATE '2008-01-01' AND DATE '2010-12-31', true)" }
$yr     = "regexp_extract(source_file,'_(20[0-9]{2})_',1)"
function OverlapX([string]$startExpr, [string]$endExpr) { "coalesce(NOT (CAST($endExpr AS date) >= DATE '2008-01-01' AND CAST($startExpr AS date) <= DATE '2010-12-31'), true)" }
$orphan = "bene_match IS NULL"
$orphanReason = "desynpuf_id not found in beneficiary summary (same sample)"

$cfg = @{
 beneficiary_summary = @{ key="desynpuf_id, $yr, sample_id"; need=@('desynpuf_id','bene_birth_dt','source_file'); rules=@(
   @('BEN_001', (Miss 'desynpuf_id'), 'desynpuf_id missing'),
   @('BEN_002', "$(D 'bene_birth_dt') IS NULL", 'birth date missing or unparseable'),
   @('BEN_003', "coalesce($yr NOT IN ('2008','2009','2010'), true)", 'beneficiary year not in 2008-2010')) }
 inpatient_claims = @{ key="desynpuf_id, clm_id, segment, sample_id"; need=@('desynpuf_id','clm_id','segment','clm_admsn_dt','nch_bene_dschrg_dt','clm_from_dt','clm_pmt_amt'); rules=@(
   @('IP_001', "$(Miss 'desynpuf_id') OR $(Miss 'clm_id')", 'desynpuf_id or clm_id missing'),
   @('IP_002', "$(D 'clm_admsn_dt') IS NULL", 'admission date missing or unparseable'),
   @('IP_003', "$(D 'nch_bene_dschrg_dt') < $(D 'clm_admsn_dt')", 'discharge before admission'),
   @('IP_004', (BadAmt 'clm_pmt_amt'), 'payment amount negative or not numeric'),
   @('IP_005', (OverlapX "coalesce($(D 'clm_from_dt'), $(D 'clm_admsn_dt'))" "coalesce($(D 'nch_bene_dschrg_dt'), $(D 'clm_from_dt'))"), 'claim lies entirely outside 2008-2010 or has no usable dates'),
   @('IP_006', $orphan, $orphanReason)) }
 outpatient_claims = @{ key="desynpuf_id, clm_id, segment, sample_id"; need=@('desynpuf_id','clm_id','segment','clm_from_dt','clm_pmt_amt'); rules=@(
   @('OP_001', "$(Miss 'desynpuf_id') OR $(Miss 'clm_id')", 'desynpuf_id or clm_id missing'),
   @('OP_002', (OverlapX "coalesce($(D 'clm_from_dt'), $(D 'clm_thru_dt'))" "coalesce($(D 'clm_thru_dt'), $(D 'clm_from_dt'))"), 'claim lies entirely outside 2008-2010 or has no usable dates'),
   @('OP_003', (BadAmt 'clm_pmt_amt'), 'payment amount negative or not numeric'),
   @('OP_004', $orphan, $orphanReason)) }
 prescription_drug_events = @{ key="desynpuf_id, pde_id, sample_id"; need=@('desynpuf_id','pde_id','srvc_dt','tot_rx_cst_amt'); rules=@(
   @('RX_001', "$(Miss 'desynpuf_id') OR $(Miss 'pde_id')", 'desynpuf_id or pde_id missing'),
   @('RX_002', (BadRange 'srvc_dt'), 'service date missing or outside 2008-2010'),
   @('RX_003', (BadAmt 'tot_rx_cst_amt'), 'total cost negative or not numeric'),
   @('RX_004', $orphan, $orphanReason)) }
 carrier_claims = @{ key="desynpuf_id, clm_id, sample_id"; need=@('desynpuf_id','clm_id','clm_from_dt','line_nch_pmt_amt_1'); rules=@(
   @('CAR_001', "$(Miss 'desynpuf_id') OR $(Miss 'clm_id')", 'desynpuf_id or clm_id missing'),
   @('CAR_002', (BadRange 'clm_from_dt'), 'claim start date missing or outside 2008-2010'),
   @('CAR_003', (BadAmt 'line_nch_pmt_amt_1'), 'line 1 payment negative or not numeric'),
   @('CAR_004', $orphan, $orphanReason)) }
}

function Build-Silver([string]$t) {
  $cf   = $cfg[$t]
  $cols = Query-Athena "SHOW COLUMNS IN bronze_${t}" | ForEach-Object { $_.Trim() } | Where-Object { $_ }
  $missing = $cf.need | Where-Object { $cols -notcontains $_ }
  if ($missing) { Write-Host "STOP: bronze_${t} lacks columns: $missing"; return }
  $data    = $cols | Where-Object { $_ -ne 'sample_id' }
  $caseId  = ($cf.rules | ForEach-Object { "WHEN $($_[1]) THEN '$($_[0])'" }) -join "`n    "
  $caseRsn = ($cf.rules | ForEach-Object { "WHEN $($_[1]) THEN '$($_[2])'" }) -join "`n    "
  $sel     = ($data | ForEach-Object { (Cast-Expr $_) + " AS $_" }) -join ",`n  "
  $extra   = ""
  if ($t -eq 'beneficiary_summary') { $extra = ",`n  CAST($yr AS integer) AS bene_year" }
  $qsel    = $data -join ", "
  $bm = ""; $join = ""
  if ($t -ne 'beneficiary_summary') {
    $bm   = ", bn.bid AS bene_match"
    $join = "LEFT JOIN (SELECT DISTINCT sample_id AS bs, desynpuf_id AS bid FROM silver_beneficiary_summary) bn ON b.sample_id = bn.bs AND b.desynpuf_id = bn.bid"
  }

  $stg = @"
CREATE OR REPLACE VIEW stg_${t} AS
SELECT x.*,
  CASE
    $caseId
  END AS rule_id,
  CASE
    $caseRsn
  END AS reason_text
FROM (
  SELECT b.*$bm, row_number() OVER (PARTITION BY $($cf.key) ORDER BY load_ts, source_file) AS rn
  FROM bronze_${t} b
  $join
) x
"@
  $silver = @"
CREATE TABLE silver_${t}
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/silver/${t}/',
      partitioned_by=ARRAY['sample_id']) AS
SELECT
  $sel$extra,
  sample_id
FROM stg_${t}
WHERE rn = 1 AND rule_id IS NULL
"@
  $quar = @"
CREATE TABLE quarantine_${t}
WITH (format='PARQUET', write_compression='SNAPPY',
      external_location='s3://$bucket/quarantine/${t}/',
      partitioned_by=ARRAY['sample_id']) AS
SELECT $qsel, rule_id, reason_text, sample_id
FROM stg_${t}
WHERE rn = 1 AND rule_id IS NOT NULL
"@
  New-Item -ItemType Directory -Force "$repo\sql\silver" | Out-Null
  ($stg + ";`n`n" + $silver + ";`n`n" + $quar + ";") | Set-Content -Encoding ascii "$repo\sql\silver\${t}.sql"

  Query-Athena "DROP TABLE IF EXISTS silver_${t}"     | Out-Null
  Query-Athena "DROP TABLE IF EXISTS quarantine_${t}" | Out-Null
  aws s3 rm "s3://$bucket/silver/${t}/"     --recursive --region $region | Out-Null
  aws s3 rm "s3://$bucket/quarantine/${t}/" --recursive --region $region | Out-Null

  Write-Host "== ${t}: view =="       ; Query-Athena $stg
  Write-Host "== ${t}: silver =="     ; Query-Athena $silver
  Write-Host "== ${t}: quarantine ==" ; Query-Athena $quar
}

function Prove-Silver([string]$t) {
  $sql = @"
SELECT '${t}' AS tbl, a.sample_id, a.bronze_rows, a.dup_rows,
  coalesce(s.n,0) AS silver_rows, coalesce(q.n,0) AS quarantine_rows,
  coalesce(s.n,0) + coalesce(q.n,0) + a.dup_rows = a.bronze_rows AS match
FROM (SELECT sample_id, count(*) AS bronze_rows, count_if(rn > 1) AS dup_rows FROM stg_${t} GROUP BY sample_id) a
LEFT JOIN (SELECT sample_id, count(*) AS n FROM silver_${t}     GROUP BY sample_id) s ON a.sample_id = s.sample_id
LEFT JOIN (SELECT sample_id, count(*) AS n FROM quarantine_${t} GROUP BY sample_id) q ON a.sample_id = q.sample_id
ORDER BY a.sample_id
"@
  Query-Athena $sql | Select-Object -Skip 1
}



