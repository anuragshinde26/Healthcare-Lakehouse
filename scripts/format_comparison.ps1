# File: scripts/format_comparison.ps1
# What it does: builds plain and partitioned Parquet copies of Sample 1 carrier claims (in s3://<bucket>/experiments/) and measures data scanned, time and cost of the same queries on CSV vs Parquet vs partitioned Parquet.
. .\scripts\athena_helpers.ps1
function Build-FormatCopies {
  $sel = "desynpuf_id, clm_id, clm_from_dt, " + ((1..13 | ForEach-Object { "line_nch_pmt_amt_$_" }) -join ", ")
  aws s3 rm s3://$bucket/experiments/ --recursive --quiet
  Query-Athena "DROP TABLE IF EXISTS fmt_carrier_parquet" | Out-Null
  Query-Athena "DROP TABLE IF EXISTS fmt_carrier_parquet_part" | Out-Null
  Query-Athena "CREATE TABLE fmt_carrier_parquet WITH (format='PARQUET', parquet_compression='SNAPPY', external_location='s3://$bucket/experiments/carrier_parquet/') AS SELECT $sel, year(clm_from_dt) AS claim_year FROM silver_carrier_claims WHERE sample_id = 1" | Out-Null
  Query-Athena "CREATE TABLE fmt_carrier_parquet_part WITH (format='PARQUET', parquet_compression='SNAPPY', partitioned_by=ARRAY['claim_year'], external_location='s3://$bucket/experiments/carrier_parquet_part/') AS SELECT $sel, year(clm_from_dt) AS claim_year FROM silver_carrier_claims WHERE sample_id = 1" | Out-Null
  Query-Athena "SELECT 'plain' AS t, count(*) AS n FROM fmt_carrier_parquet UNION ALL SELECT 'partitioned', count(*) FROM fmt_carrier_parquet_part"
}

function Measure-Query($fmt, $name, $sql) {
  $id = aws athena start-query-execution --work-group lakehouse --query-execution-context Database=lakehouse --result-configuration OutputLocation=s3://$bucket/athena-results/ --query-string $sql --region $region --query QueryExecutionId --output text
  do { Start-Sleep -Seconds 3; $st = aws athena get-query-execution --query-execution-id $id --region $region --query QueryExecution.Status.State --output text } while ($st -eq "QUEUED" -or $st -eq "RUNNING")
  if ($st -ne "SUCCEEDED") { return [pscustomobject]@{ Format=$fmt; Query=$name; Status=$st; ScannedMB=0; Seconds=0; CostUSD=0; ResultHash="n/a" } }
  $p = (aws athena get-query-execution --query-execution-id $id --region $region --query "[QueryExecution.Statistics.DataScannedInBytes,QueryExecution.Statistics.EngineExecutionTimeInMillis]" --output text) -split "\s+"
  $rows = aws athena get-query-results --query-execution-id $id --region $region --query "ResultSet.Rows[].Data[].VarCharValue" --output text
  $h = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($rows))).Replace("-","").Substring(0,8)
  $bytes = [double]$p[0]
  [pscustomobject]@{ Format=$fmt; Query=$name; Status=$st; ScannedMB=[math]::Round($bytes/1MB,1); Seconds=[math]::Round([double]$p[1]/1000,1); CostUSD=[math]::Round([math]::Max($bytes,10485760)/1e12*5,5); ResultHash=$h }
}

function Run-FormatTests {
  $e = (1..13 | ForEach-Object { "coalesce(try_cast(line_nch_pmt_amt_$_ AS double),0)" }) -join " + "
  $agg = "count(*) AS claims, round(sum($e),0) AS total_payment"
  $res = @()
  $res += Measure-Query "CSV" "Q1 all years" "SELECT substr(clm_from_dt,1,4) AS claim_year, $agg FROM raw_carrier_claims WHERE sample_id = 1 GROUP BY 1 ORDER BY 1"
  $res += Measure-Query "Parquet" "Q1 all years" "SELECT claim_year, $agg FROM fmt_carrier_parquet GROUP BY 1 ORDER BY 1"
  $res += Measure-Query "Parquet partitioned" "Q1 all years" "SELECT claim_year, $agg FROM fmt_carrier_parquet_part GROUP BY 1 ORDER BY 1"
  $res += Measure-Query "CSV" "Q2 year 2009" "SELECT $agg FROM raw_carrier_claims WHERE sample_id = 1 AND substr(clm_from_dt,1,4) = '2009'"
  $res += Measure-Query "Parquet" "Q2 year 2009" "SELECT $agg FROM fmt_carrier_parquet WHERE claim_year = 2009"
  $res += Measure-Query "Parquet partitioned" "Q2 year 2009" "SELECT $agg FROM fmt_carrier_parquet_part WHERE claim_year = 2009"
  $hdr = @("# File: tests/results/format_comparison.txt", "# What it does: same queries on Sample 1 carrier claims as CSV, plain Parquet and partitioned Parquet. Cost = data scanned x 5 USD per TB (10 MB minimum per query). Equal ResultHash within a query = same answer.", "")
  $tbl = ($res | Format-Table -AutoSize | Out-String -Width 200)
  Set-Content -Path tests\results\format_comparison.txt -Value ($hdr + $tbl) -Encoding ascii
  $tbl
}

