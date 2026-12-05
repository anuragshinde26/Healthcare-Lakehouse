# File: scripts\teardown.ps1
# What it does: removes every AWS resource of this project.
# Default = dry run (lists only). Use -Real to delete.
# Run only AFTER the demo and after saving evidence.
param([switch]$Real)
$env:AWS_PAGER = ""
$region = "ap-southeast-2"
$bucket = "healthcare-lakehouse-anurag-4821"
$db = "lakehouse"
$wg = "lakehouse"
$sm = "lakehouse-pipeline"
$topic = "lakehouse-pipeline-alerts"
$fns = @("lakehouse-run-sql","lakehouse-check","lakehouse-trigger")
$roles = @("lakehouse-lambda-sql-role","lakehouse-sfn-role","lakehouse-trigger-role")
$users = @("lakehouse-raj-readonly")

function Words($t) {
  @(($t -split "\s+") | Where-Object { $_ -and $_ -ne "None" })
}

Write-Host "Looking at what exists (read-only)..."
$smArn = aws stepfunctions list-state-machines --region $region --query "stateMachines[?name=='$sm'].stateMachineArn" --output text
$topicArn = aws sns list-topics --region $region --query "Topics[?ends_with(TopicArn,':$topic')].TopicArn" --output text
$tabs = Words (aws glue get-tables --database-name $db --region $region --query "TableList[].Name" --output text 2>$null)
$fnsHere = @($fns | Where-Object {
  aws lambda get-function --function-name $_ --region $region 2>$null | Out-Null
  $LASTEXITCODE -eq 0 })
$rolesHere = @($roles | Where-Object {
  aws iam get-role --role-name $_ 2>$null | Out-Null
  $LASTEXITCODE -eq 0 })
$usersHere = @($users | Where-Object {
  aws iam get-user --user-name $_ 2>$null | Out-Null
  $LASTEXITCODE -eq 0 })
aws s3api head-bucket --bucket $bucket 2>$null
$hasBucket = ($LASTEXITCODE -eq 0)
$objInfo = "bucket not found"
if ($hasBucket) {
  $objInfo = (aws s3 ls "s3://$bucket" --recursive --summarize | Select-Object -Last 2) -join " | "
}

Write-Host ""
Write-Host "=== WILL DELETE ==="
Write-Host "S3 notification rule on bucket : $hasBucket"
Write-Host "State machine                  : $sm  (found: $([bool]$smArn))"
Write-Host "Lambdas                        : $($fnsHere -join ', ')"
Write-Host "Lambda log groups              : /aws/lambda/<each lambda>"
Write-Host "IAM roles                      : $($rolesHere -join ', ')"
Write-Host "IAM users (Raj read-only)      : $($usersHere -join ', ')"
Write-Host "SNS topic                      : $topic  (found: $([bool]$topicArn))"
Write-Host "Glue/Athena tables ($($tabs.Count))        : $($tabs -join ', ')"
Write-Host "Glue database / Athena workgroup: $db / $wg"
Write-Host "S3 bucket                      : $bucket -> $objInfo"
Write-Host "NOT touched: budget, your IAM user Anurag-admin and its key."
Write-Host ""

if (-not $Real) {
  Write-Host "DRY RUN: nothing was deleted."
  Write-Host "To delete for real: .\scripts\teardown.ps1 -Real"
  return
}
$want = "DELETE $bucket"
$typed = Read-Host "Type exactly: $want"
if ($typed -cne $want) { Write-Host "Cancelled. Nothing deleted."; return }

function Step($t) { Write-Host "-> $t" }

Step "S3 notification rule"
if ($hasBucket) {
  $tmp = Join-Path $env:TEMP "empty_notif.json"
  Set-Content -Path $tmp -Value "{}" -Encoding ascii
  aws s3api put-bucket-notification-configuration --bucket $bucket --notification-configuration "file://$tmp"
}

Step "State machine"
if ($smArn -and $smArn -ne "None") {
  aws stepfunctions delete-state-machine --state-machine-arn $smArn --region $region
}

Step "Lambdas and their log groups"
foreach ($f in $fnsHere) {
  aws lambda delete-function --function-name $f --region $region
}
foreach ($f in $fns) {
  aws logs delete-log-group --log-group-name "/aws/lambda/$f" --region $region 2>$null
}

Step "IAM roles (inline + attached policies first)"
foreach ($r in $rolesHere) {
  foreach ($n in (Words (aws iam list-role-policies --role-name $r --query "PolicyNames" --output text))) {
    aws iam delete-role-policy --role-name $r --policy-name $n
  }
  foreach ($a in (Words (aws iam list-attached-role-policies --role-name $r --query "AttachedPolicies[].PolicyArn" --output text))) {
    aws iam detach-role-policy --role-name $r --policy-arn $a
  }
  aws iam delete-role --role-name $r
}

Step "IAM user for Raj (if it exists)"
foreach ($u in $usersHere) {
  foreach ($k in (Words (aws iam list-access-keys --user-name $u --query "AccessKeyMetadata[].AccessKeyId" --output text))) {
    aws iam delete-access-key --user-name $u --access-key-id $k
  }
  aws iam delete-login-profile --user-name $u 2>$null
  foreach ($n in (Words (aws iam list-user-policies --user-name $u --query "PolicyNames" --output text))) {
    aws iam delete-user-policy --user-name $u --policy-name $n
  }
  foreach ($a in (Words (aws iam list-attached-user-policies --user-name $u --query "AttachedPolicies[].PolicyArn" --output text))) {
    aws iam detach-user-policy --user-name $u --policy-arn $a
  }
  aws iam delete-user --user-name $u
}

Step "SNS topic"
if ($topicArn -and $topicArn -ne "None") {
  aws sns delete-topic --topic-arn $topicArn --region $region
}

Step "Glue/Athena tables, database, workgroup"
foreach ($t in $tabs) {
  aws glue delete-table --database-name $db --name $t --region $region
}
aws glue delete-database --name $db --region $region 2>$null
aws athena delete-work-group --work-group $wg --recursive-delete-option --region $region 2>$null

Step "S3 bucket contents and bucket"
if ($hasBucket) {
  $ver = aws s3api get-bucket-versioning --bucket $bucket --query Status --output text
  if ($ver -eq "Enabled") { Write-Host "WARNING: versioning is on; old versions may remain." }
  aws s3 rm "s3://$bucket" --recursive --only-show-errors
  aws s3 rb "s3://$bucket"
}

Write-Host ""
Write-Host "=== LEFT OVER CHECK (all should be empty / not found) ==="
aws lambda list-functions --region $region --query "Functions[?starts_with(FunctionName,'lakehouse')].FunctionName" --output text
aws s3api head-bucket --bucket $bucket 2>&1 | Select-Object -First 1
Write-Host "Teardown finished. Last manual step: delete your access key."
