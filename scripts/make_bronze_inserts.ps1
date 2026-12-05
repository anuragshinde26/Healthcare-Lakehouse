# File: scripts/make_bronze_inserts.ps1
# What it does: reads sql/bronze/bronze_<table>.sql (the Sample 1 CTAS) and writes
#   sql/bronze/incremental/bronze_insert_<table>.sql, which loads only samples not yet in Bronze.
$tables = "beneficiary_summary","inpatient_claims","outpatient_claims","prescription_drug_events","carrier_claims"
$utf8 = New-Object System.Text.UTF8Encoding($false)
foreach ($t in $tables) {
  $src = [System.IO.File]::ReadAllText("$PWD\sql\bronze\bronze_$t.sql")
  $m = [regex]::Match($src, '(?s)AS SELECT\s*(.*?)"\$path" AS source_file,\s*cast\(current_timestamp AS timestamp\) AS load_ts,\s*''b001'' AS batch_id,\s*sample_id\s*FROM raw_' + $t)
  if (-not $m.Success) { Write-Host "SKIPPED $t : unexpected layout" -ForegroundColor Red; continue }
  $cols = $m.Groups[1].Value.TrimEnd()
  $sql  = "-- File: sql/bronze/incremental/bronze_insert_$t.sql`n"
  $sql += "-- What it does: adds every raw sample not yet in bronze_$t; batch_id comes from the sample number, so a second run adds nothing.`n"
  $sql += "INSERT INTO bronze_$t`nSELECT`n  $cols`n"
  $sql += "  `"`$path`",`n  cast(current_timestamp AS timestamp),`n  'b' || lpad(cast(sample_id AS varchar), 3, '0'),`n  sample_id`n"
  $sql += "FROM raw_$t`nWHERE sample_id NOT IN (SELECT DISTINCT sample_id FROM bronze_$t);`n"
  [System.IO.File]::WriteAllText("$PWD\sql\bronze\incremental\bronze_insert_$t.sql", $sql, $utf8)
  Write-Host "written bronze_insert_$t.sql"
}