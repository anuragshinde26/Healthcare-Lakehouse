# Test plan (DRAFT - review CHECK lines before submitting)

File: docs/test_plan.md
What it does: lists every test, how it is run, the expected result,
and where the evidence is. All results below were already obtained;
this plan records them. Re-run everything with
scripts\project_health_check.ps1 (read-only, about 40 PASS/FAIL lines).

Data is synthetic (CMS DE-SynPUF Samples 1-3, 2008-2010), so the tests
prove the method, not clinical findings.

## A. Data tests (Bronze, Silver, Gold)

| ID | Test | How | Expected result | Evidence |
|---|---|---|---|---|
| A1 | Raw files complete | Compare 24 raw CSVs in S3 with local files | All 24 match | health check |
| A2 | Bronze = raw | Row count per table and sample vs raw | 15 of 15 match; batches b001, b002, b003 | health check |
| A3 | Silver reconciliation | silver + quarantine + removed duplicates = bronze, per table | 15 of 15 match; no duplicates, no orphan claims | Prove-Silver in build_silver.ps1; docs/silver_handoff.md |
| A4 | Quality rules | 21 rules in rules/quality_rules.csv, all severity reject | Failing rows go to quarantine with rule_id and reason | rules/quality_rules.csv |
| A5 | Negative payments | Rule rejects negative payments | Row quarantined | rules/quality_rules.csv |
| A6 | Date rule | Reject only if claim lies entirely outside 2008-2010 or has no usable date | Stays from 2007 into 2008 are kept | docs/kpi_specs.md |
| A7 | Gold = Silver | Gold row counts and payment totals vs Silver | Match; total payments 3,785,546,860 dollars | health check |

## B. KPI tests

| ID | Test | How | Expected result | Evidence |
|---|---|---|---|---|
| B1 | Independent recompute | prototype/kpi_prototype.py (DuckDB on raw CSVs, no AWS) vs Gold, Sample 1 | Exact match | prototype output (CHECK: saved file name) |
| B2 | Readmissions 2008 | Sample 1 | 27,574 stays, 4,048 readmissions (193 same-day) | B1 |
| B3 | Readmissions 2009 | Sample 1 | 25,203 stays, 2,013 readmissions (73 same-day) | B1 |
| B4 | Readmissions 2010 | Sample 1 | 13,556 stays, 641 readmissions (22 same-day) | B1 |
| B5 | Length of stay | Discharge minus admission vs file utilization days | Same for 94.6 percent of stays | docs/kpi_specs.md |
| B6 | Hand check | 21 stays checked by hand | 21/21 dates, 13/13 gaps, 6/6 flags | docs/hand_check.md (not yet reviewed by Raj) |
| B7 | Dashboard numbers | Sample 1 only, 2008-2010 | 66,333 stays, 6,414 readmissions, 9.7 percent; with same-day gaps 6,702 and 10.1 percent; same-day gaps card 288 | dashboard screenshot (CHECK: save one) |

## C. Pipeline tests

| ID | Test | How | Expected result | Evidence |
|---|---|---|---|---|
| C1 | Full run | Start the state machine lakehouse-pipeline | SUCCEEDED in about 5 minutes; success email sent | run_pipeline.ps1 (strip account number from any saved ARN) |
| C2 | S3 trigger | Upload empty file raw/_DONE | Pipeline starts; skipped if a run is already RUNNING | setup_trigger.ps1 |
| C3 | Failure handling | Deliberate failure | Failure email and Fail state | tests/results/failure_test_history.txt |
| C4 | Quality gate | Stop if more than 5 percent of a table is quarantined | Pipeline stops before Gold | orchestration definition |
| C5 | Idempotency | Repeat run with all 3 samples already loaded | Repeat run adds nothing | tests/results/idempotency_test.txt |

Honest limit of C5: all 3 samples were already loaded, so it proves a
repeat run adds nothing. It did not load a brand-new sample.

## D. Performance and design test

| ID | Test | Expected result | Evidence |
|---|---|---|---|
| D1 | Athena format comparison | Parquet scans about 72 times less than CSV; partitioning helps only when filtering on the partition column | tests/results/format_comparison.txt |

Limits of D1: 16 columns, 3 year-partitions, Sample 1 only.

## E. Security and cost checks

| ID | Check | Expected result | Evidence |
|---|---|---|---|
| E1 | Bucket private and encrypted | Public access blocked, AES256 | health check |
| E2 | Dashboard reads Gold only | Guard in dashboard/data.py refuses bronze_, silver_, raw_, quarantine_ | dashboard/data.py |
| E3 | Cost control | Monthly budget 50 dollars, alerts at 85, 100 and forecast 100 percent; Athena workgroup 10 GB scan limit | Billing page |
| E4 | Teardown | Dry run lists all resources and deletes nothing; real mode needs typed confirmation | scripts\teardown.ps1 |

## Known gaps

- Chronic-condition flag coding (1 = present, 2 = no) is an assumption.
- A brand-new sample load was not tested (see C5).
- Hand check not yet reviewed by Raj.
