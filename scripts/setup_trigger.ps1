# File: scripts/setup_trigger.ps1
# What it does: creates (or updates) the S3 trigger: role, Lambda lakehouse-trigger,
#   S3 permission and the notification rule for raw/_DONE. Safe to run twice.
#   Needs the state machine lakehouse-pipeline to exist. No account number is saved.
$env:AWS_PAGER = ""
$region = "ap-southeast-2"
$bucket = "healthcare-lakehouse-anurag-4821"
$acct = (aws sts get-caller-identity --query Account --output text)
$sm = (aws stepfunctions list-state-machines --region $region --query "stateMachines[?name=='lakehouse-pipeline'].stateMachineArn | [0]" --output text)
$tmp = $env:TEMP
$role = "arn:aws:iam::${acct}:role/lakehouse-trigger-role"

Write-Host "1. Role"
aws iam get-role --role-name lakehouse-trigger-role 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
  aws iam create-role --role-name lakehouse-trigger-role --assume-role-policy-document file://orchestration/iam/lambda_trust.json | Out-Null
  Start-Sleep -Seconds 10
}
$pol = (Get-Content orchestration\iam\trigger_policy.template.json -Raw).Replace("ACCOUNT_ID",$acct).Replace("REGION_NAME",$region)
Set-Content -Path "$tmp\trigger_policy.json" -Value $pol -Encoding ascii
aws iam put-role-policy --role-name lakehouse-trigger-role --policy-name trigger-inline --policy-document "file://$tmp\trigger_policy.json"
Remove-Item "$tmp\trigger_policy.json"

Write-Host "2. Lambda"
Compress-Archive -Path orchestration\lambda_trigger\handler.py -DestinationPath "$tmp\trigger.zip" -Force
aws lambda get-function --function-name lakehouse-trigger --region $region 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
  aws lambda create-function --function-name lakehouse-trigger --runtime python3.12 --handler handler.lambda_handler --role $role --zip-file "fileb://$tmp\trigger.zip" --timeout 10 --memory-size 128 --environment "Variables={STATE_MACHINE_ARN=$sm}" --region $region | Out-Null
} else {
  aws lambda update-function-code --function-name lakehouse-trigger --zip-file "fileb://$tmp\trigger.zip" --region $region | Out-Null
}
Remove-Item "$tmp\trigger.zip"

Write-Host "3. S3 permission (an error saying it already exists is fine)"
aws lambda add-permission --function-name lakehouse-trigger --statement-id s3-invoke --action lambda:InvokeFunction --principal s3.amazonaws.com --source-arn "arn:aws:s3:::$bucket" --source-account $acct --region $region 2>$null | Out-Null

Write-Host "4. S3 notification for raw/_DONE (replaces the bucket's notification settings)"
$cfg = @{ LambdaFunctionConfigurations = @(@{
  Id = "raw-done-marker"
  LambdaFunctionArn = "arn:aws:lambda:${region}:${acct}:function:lakehouse-trigger"
  Events = @("s3:ObjectCreated:*")
  Filter = @{ Key = @{ FilterRules = @(@{ Name = "prefix"; Value = "raw/_DONE" }) } }
}) } | ConvertTo-Json -Depth 8 -Compress
Set-Content -Path "$tmp\notif.json" -Value $cfg -Encoding ascii
aws s3api put-bucket-notification-configuration --bucket $bucket --notification-configuration "file://$tmp\notif.json" --region $region
Remove-Item "$tmp\notif.json"
Write-Host "Done. Upload raw/_DONE to start a run."
