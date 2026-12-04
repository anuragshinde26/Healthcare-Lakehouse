# File: scripts/athena_helpers.ps1
# What it does: shared setup for every Athena script in this project.
#   - sets AWS CLI options and the project variables ($bucket, $region, $repo, $tables)
#   - defines Query-Athena: runs one SQL statement in the "lakehouse" workgroup,
#     waits until it finishes, and prints the result rows as text separated by |
# How to use: load it first, with a dot and a space:   . .\scripts\athena_helpers.ps1
# Notes: contains NO keys or passwords; it uses your own AWS CLI login.

$env:AWS_PAGER = ""
$bucket = "healthcare-lakehouse-anurag-4821"
$region = "ap-southeast-2"
$repo   = "C:\lakehouse-project"
$tables = "beneficiary_summary","inpatient_claims","outpatient_claims","prescription_drug_events","carrier_claims"

function Query-Athena([string]$sql) {
  $f = Join-Path $env:TEMP "athena_q.sql"
  [IO.File]::WriteAllText($f, $sql, (New-Object Text.UTF8Encoding($false)))
  $id = aws athena start-query-execution --query-string "file://$f" `
        --work-group lakehouse --query-execution-context Database=lakehouse `
        --region $region --query QueryExecutionId --output text
  do {
    Start-Sleep 2
    $st = aws athena get-query-execution --query-execution-id $id --region $region `
          --query QueryExecution.Status.State --output text
  } while ($st -eq "QUEUED" -or $st -eq "RUNNING")
  if ($st -ne "SUCCEEDED") {
    aws athena get-query-execution --query-execution-id $id --region $region `
      --query QueryExecution.Status.StateChangeReason --output text
    return
  }
  $res = aws athena get-query-results --query-execution-id $id --region $region `
         --max-results 1000 --output json | ConvertFrom-Json
  foreach ($r in $res.ResultSet.Rows) {
    ($r.Data | ForEach-Object { $_.VarCharValue }) -join "|"
  }
}

