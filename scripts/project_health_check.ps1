# File: scripts/project_health_check.ps1
# What it does: read-only health check of the whole lakehouse project. Prints PASS or FAIL per check.
Set-Location C:\lakehouse-project
. .\scripts\athena_helpers.ps1
$env:AWS_PAGER = ""
$script:fails = 0
function Show($ok, $msg) {
  if ($ok) { "[PASS] $msg" } else { "[FAIL] $msg"; $script:fails++ }
}
function Rows($sql) {
  $o = (Query-Athena $sql *>&1 | Out-String).Trim() -split "\r?\n"
  $o | Select-Object -Skip 1 | Where-Object { $_ }
}
"--- 1. Data layers ---"
$parts = foreach ($t in $tables) {
  "SELECT '$t' t, (SELECT count(*) FROM bronze_$t) b, (SELECT count(*) FROM silver_$t) s, (SELECT count(*) FROM quarantine_$t) q"
}
foreach ($r in (Rows ($parts -join " UNION ALL "))) {
  $p = $r -split '\|'
  $ok = [int64]$p[1] -eq ([int64]$p[2] + [int64]$p[3])
  Show $ok "Bronze = Silver + quarantine: $($p[0]) ($($p[1]) rows)"
}
$bp = foreach ($t in $tables) {
  "SELECT '$t' t, sample_id, count(DISTINCT batch_id) c FROM bronze_$t GROUP BY sample_id"
}
$bad = @(Rows ($bp -join " UNION ALL ") | Where-Object { ($_ -split '\|')[2] -ne "1" })
Show ($bad.Count -eq 0) "Bronze: exactly one batch per sample"
"--- 2. Gold ---"
$g = @(
 "SELECT 'inpatient' k, (SELECT count(*) FROM gold_fact_inpatient_claim) g, (SELECT count(*) FROM silver_inpatient_claims) s",
 "SELECT 'outpatient', (SELECT count(*) FROM gold_fact_outpatient_claim), (SELECT count(*) FROM silver_outpatient_claims)",
 "SELECT 'carrier', (SELECT count(*) FROM gold_fact_carrier_claim), (SELECT count(*) FROM silver_carrier_claims)",
 "SELECT 'beneficiary', (SELECT count(*) FROM gold_dim_beneficiary), (SELECT count(*) FROM silver_beneficiary_summary)"
)
foreach ($r in (Rows ($g -join " UNION ALL "))) {
  $p = $r -split '\|'
  Show ($p[1] -eq $p[2]) "Gold rows = Silver rows: $($p[0]) ($($p[1]))"
}
$gt = "gold_dim_date","gold_dim_beneficiary","gold_fact_inpatient_claim","gold_fact_outpatient_claim","gold_fact_carrier_claim","gold_inpatient_stay_flags","gold_kpi_readmission","gold_kpi_length_of_stay","gold_kpi_cost_by_condition_count","gold_dq_results"
$gq = $gt | ForEach-Object { "SELECT '$_' t, count(*) n FROM $_" }
foreach ($r in (Rows ($gq -join " UNION ALL "))) {
  $p = $r -split '\|'
  Show ([int64]$p[1] -gt 0) "Gold table has rows: $($p[0])"
}
"--- 3. AWS pipeline ---"
$sm = aws stepfunctions list-state-machines --query "stateMachines[?name=='lakehouse-pipeline'].stateMachineArn | [0]" --output text
$smst = aws stepfunctions describe-state-machine --state-machine-arn $sm --query status --output text
Show ($smst -eq "ACTIVE") "state machine lakehouse-pipeline is $smst"
$st = aws stepfunctions list-executions --state-machine-arn $sm --max-results 1 --query "executions[0].status" --output text
Show ($st -eq "SUCCEEDED") "latest pipeline run: $st"
foreach ($f in "lakehouse-run-sql","lakehouse-check","lakehouse-trigger") {
  $n = aws lambda get-function --function-name $f --query Configuration.FunctionName --output text 2>$null
  Show ($n -eq $f) "Lambda exists: $f"
}
$nt = aws s3api get-bucket-notification-configuration --bucket $bucket --output json | Out-String
Show ($nt -match "raw/_DONE") "S3 trigger rule for raw/_DONE exists"
$sns = aws sns list-topics --output text
Show ($sns -match "lakehouse-pipeline-alerts") "SNS topic lakehouse-pipeline-alerts exists"
"--- 4. Git and files ---"
$dirty = @(git status --porcelain | Where-Object { $_ -notmatch "project_health_check" })
Show ($dirty.Count -eq 0) "git status clean ($($dirty.Count) changes)"
git fetch -q 2>$null
$ahead = git rev-list --count "origin/main..HEAD" 2>$null
Show ($ahead -eq "0") "everything pushed ($ahead commits waiting)"
$acct = aws sts get-caller-identity --query Account --output text; $leak = @(git grep -lF $acct -- . 2>$null)
Show ($leak.Count -eq 0) "account number not in any tracked file"
$leak
$bad = @(git ls-files | Where-Object { $_ -match "\.(zip|pem)$" -or ($_ -match "\.csv$" -and $_ -ne "rules/quality_rules.csv") })
Show ($bad.Count -eq 0) "no data, zip or key files tracked"
$bad
Show ((Get-Content .\rules\quality_rules.csv).Count -eq 22) "quality_rules.csv has 21 rules (22 lines)"
Show ((Get-Content .\.gitignore) -contains "*.zip") ".gitignore contains *.zip"
$need = "tests/results/failure_test_history.txt","tests/results/format_comparison.txt","tests/results/idempotency_test.txt","docs/hand_check.md","docs/kpi_specs.md","docs/gold_schema.md"
foreach ($f in $need) { Show (Test-Path $f) "file exists: $f" }
"--- Result ---"
if ($script:fails -eq 0) { "ALL CHECKS PASSED" } else { "$($script:fails) CHECK(S) FAILED - paste me the [FAIL] lines" }

