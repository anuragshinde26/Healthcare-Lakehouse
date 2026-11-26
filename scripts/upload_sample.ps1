<#
 Upload one sample's CSV files to raw/<table>/sample=<n>/ in the project bucket.
 Usage:  .\scripts\upload_sample.ps1 -Sample 2                  (everything except carrier)
         .\scripts\upload_sample.ps1 -Sample 2 -IncludeCarrier  (carrier files too; large, use a stable connection)
 Expects CSVs in C:\Healthcare_Data\Sample<n>. Uses the AWS CLI profile already configured.
#>
param(
  [Parameter(Mandatory=$true)][int]$Sample,
  [switch]$IncludeCarrier,
  [string]$Bucket = "healthcare-lakehouse-anurag-4821",
  [string]$Root = "C:\Healthcare_Data"
)
Get-ChildItem "$Root\Sample$Sample" -Filter *.csv | ForEach-Object {
  $n = $_.Name
  $t = switch -Wildcard ($n) {
    "*Beneficiary*"  {"beneficiary_summary"}
    "*Inpatient*"    {"inpatient_claims"}
    "*Outpatient*"   {"outpatient_claims"}
    "*Prescription*" {"prescription_drug_events"}
    "*Carrier*"      {"carrier_claims"}
  }
  if ($t -eq "carrier_claims" -and -not $IncludeCarrier) { return }
  aws s3 cp $_.FullName "s3://$Bucket/raw/$t/sample=$Sample/$n"
}
