# Viva slide outline (DRAFT)

File: docs/viva_slides_outline.md
What it does: slide-by-slide plan for the viva (about 10 to 15 minutes).
Each slide: title, 3 or 4 points, and what to show.

## Slide 1 - Title
Healthcare Data Lakehouse and Reporting System on AWS.
Team: Anurag (lead), Raj. CDAC Big Data Analytics, item 28.
Data: CMS DE-SynPUF synthetic Medicare claims, Samples 1-3, 2008-2010.

## Slide 2 - Problem and goal
- Raw claims are messy, large and hard to report on.
- Goal: repeatable pipeline from raw CSV to trusted KPIs.
- Synthetic data: shows the method, not clinical findings.

## Slide 3 - Architecture
Show the diagram from docs/report_part1.md.
raw -> Bronze -> Silver (+ quarantine) -> Gold -> Athena -> dashboard.
Orchestration: S3 marker -> Lambda -> Step Functions -> SNS email.

## Slide 4 - Bronze and Silver
- Bronze: Parquet, all text, plus source_file, load_ts, batch_id.
- Silver: typed, de-duplicated, 21 quality rules.
- Failing rows go to quarantine with rule_id and reason.
- Proof: silver + quarantine + duplicates = bronze (15 of 15).

## Slide 5 - Gold and KPIs
- Star schema, stay-level table, 3 KPI tables, data-quality table.
- Stay, readmission, length of stay, cost: one line each.
- Gold totals match Silver (3,785,546,860 dollars).

## Slide 6 - Orchestration
- 5 Bronze inserts, 5 Silver builds, checks, 10 Gold tables, checks.
- Quality gate: stop if more than 5 percent of a table is quarantined.
- Full run SUCCEEDED in about 5 minutes. Failure -> email + Fail state.

## Slide 7 - How we know it is correct
- Reconciliation 15 of 15, Bronze = raw 15 of 15.
- DuckDB prototype matches Gold exactly (Sample 1).
- Hand check: 21/21 dates, 13/13 gaps, 6/6 flags.
- Idempotency: repeat run adds nothing (limit: no new sample).

## Slide 8 - Results (dashboard)
Show the live dashboard or screenshots.
Sample 1, 2008-2010: 66,333 stays, 6,414 readmissions, 9.7 percent;
with same-day gaps 10.1 percent; 288 same-day gaps.

## Slide 9 - Design choices, cost, limits
- Athena SQL instead of Spark (Glue jobs blocked); serverless.
- Parquet scans about 72 times less than CSV.
- Budget 50 dollars with alerts; Athena 10 GB scan limit.
- Limits: synthetic data, flag coding assumption, no cross-sample
  readmissions, no new-sample load test.

## Slide 10 - Conclusion and future work
- Working lakehouse with proofs, tests and teardown.
- Future: MFA, infrastructure as code, Spark at scale, PHI controls.
- Questions.

## Who explains what (both are examined)
Anurag: slides 3, 4, 6, 9. Raj: slides 2, 5, 7, 8 (must read
docs/hand_check.md, docs/data_dictionary.md and docs/kpi_specs.md).
Both: slides 1, 10 and the question list in docs/report_part2.md.
