> File: docs/silver_handoff.md
> What it is: a handoff note from Anurag to Raj saying the Silver layer is ready, where it is, what was found, and what I need from Raj next.

# Silver handoff (Anurag to Raj)

## What is ready
Silver and quarantine tables for all 5 tables and Samples 1-3, built in Athena (Glue jobs are blocked on this account).
Silver rows + quarantine rows + removed duplicates = Bronze rows for every table and sample (tests/results/silver_reconciliation.txt).

## Where
- S3: silver/TABLE/ and quarantine/TABLE/ (Parquet, partitioned by sample_id)
- Athena database lakehouse: tables silver_TABLE and quarantine_TABLE
- SQL generator: scripts/build_silver.ps1, generated SQL in sql/silver/
- Draft rules (placeholders): rules/quality_rules_draft.csv
## What I need from you
1. Final quality_rules.csv (replace my draft; keep rule IDs if you can)
2. Decision on edge cases: claims starting in 2007 (reject or warn), negative payment amounts (adjustments or errors), blank claim start dates
3. Data dictionary and KPI specs

## What to check
- tests/results/silver_quarantine_summary.txt: rows quarantined per rule
- Silver column types vs your dictionary

## Findings from the first Silver run
- No duplicate rows found in any table (key includes sample_id)
- No orphan claims: every claim desynpuf_id exists in the beneficiary file of the same sample
- Inpatient quarantine about 0.5% (negative payments, claim start in 2007, blank start dates)
- Outpatient quarantine about 1.8%: about 11,000 rows per sample have no claim start or end date; about 300 start in 2007; about 2,500 have negative payments
- Beneficiary, drug events and carrier: nothing quarantined; dates fall within 2008-2010 and amounts are not negative

