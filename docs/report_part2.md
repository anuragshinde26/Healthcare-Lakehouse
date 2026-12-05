# Report, Part 2 (DRAFT - review CHECK lines)

File: docs/report_part2.md
What it does: second half of the report (results, KPIs and limits,
cost, future work, viva questions).

## 7. Results

### 7.1 Data proofs
| Check | Result |
|---|---|
| Raw CSVs in S3 vs local files | 24 of 24 match |
| Bronze rows vs raw rows | 15 of 15 match |
| Silver + quarantine + removed duplicates = Bronze | 15 of 15 match |
| Duplicates / orphan claims found | none |
| Gold row counts and payment totals vs Silver | match |
| Total payments | 3,785,546,860 dollars |

### 7.2 Readmissions, Sample 1 (matches the DuckDB prototype exactly)
| Year | Stays | Readmissions | Same-day gaps |
|---|---|---|---|
| 2008 | 27,574 | 4,048 | 193 |
| 2009 | 25,203 | 2,013 | 73 |
| 2010 | 13,556 | 641 | 22 |

Dashboard check (Sample 1, 2008-2010): 66,333 stays; headline
6,414 readmissions (9.7 percent, same-day gaps excluded); with
same-day gaps 6,702 readmissions (10.1 percent); 288 same-day gaps.

### 7.3 Pipeline tests
| Test | Result |
|---|---|
| Full run | SUCCEEDED in about 5 minutes |
| S3 trigger (upload raw/_DONE) | starts the pipeline |
| Deliberate failure | failure email and Fail state |
| Repeat run (idempotency) | adds nothing |
| Hand check | 21 stays: 21/21 dates, 13/13 gaps, 6/6 flags |
| Format comparison | Parquet scans about 72 times less than CSV |

Limits: the idempotency test used samples that were already loaded, so
it did not load a brand-new sample. The format comparison used 16
columns, 3 year-partitions and Sample 1 only; partitioning helps only
when the query filters on the partition column.

## 8. KPI definitions and limits
- Stay: claims of one beneficiary with the same admission date merged.
- Readmission: admission 0-30 days after the same beneficiary's
  previous discharge, within the same sample. The headline rate
  excludes a same-day gap (probably a transfer).
- Length of stay: discharge date minus admission date. It equals the
  file's own utilization days for 94.6 percent of stays.
- Cost: inpatient + outpatient + carrier payments per
  beneficiary-year.
- Chronic-condition flag: 1 = present, 2 = no (ASSUMPTION).
  CHECK: confirm in the Data User Guide.

Limits: synthetic data (shows the method, not clinical findings);
readmissions are not tracked across samples; no risk adjustment; the
same-day rule is a judgement.

## 9. Cost review
- Serverless design: no cluster or server runs when idle. Costs are
  Athena scans, S3 storage, Lambda, Step Functions and SNS.
- Controls: monthly budget of 50 dollars with alerts at 85 percent,
  100 percent and forecast 100 percent; Athena workgroup scan limit
  10 GB; Parquet cuts scanned data (about 72 times less than CSV in
  the format test).
- Actual spend to date: tiny. CHECK: write the real figure and credit
  expiry date from the Billing page.
- After the demo the teardown script removes every resource.

## 10. Future work
Brand-new sample load test; partitioning at larger scale; MFA on the
admin user; infrastructure as code; Glue jobs or Spark if the account
allows; cross-sample readmission tracking.

## 11. Viva questions and short answers

1. Why Athena SQL instead of Spark?
   Glue jobs are blocked on the account. Athena SQL is serverless,
   cheap at this size, and the SQL is easy to review. Spark would be
   the next step for much larger data or complex logic.
2. Is the pipeline idempotent?
   Silver and Gold are dropped and rebuilt, so a repeat gives the same
   result. Bronze inserts are batch-tagged. The test showed a repeat
   run adds nothing; it did not load a new sample.
3. What is the quality gate?
   The run stops if more than 5 percent of a table is quarantined, so
   bad data never reaches Gold.
4. How do you know the numbers are right?
   Reconciliation (silver + quarantine + duplicates = bronze), Gold
   totals match Silver, an independent DuckDB recompute matches, and a
   21-stay hand check.
5. Why does Bronze keep everything as text?
   Nothing is lost or guessed at load time; typing happens in Silver.
6. The data is synthetic. What does that mean for the KPIs?
   They show the method works, not real clinical findings.
7. How would it scale?
   Partition large tables by a column that queries filter on, keep
   Parquet, and move heavy transforms to Spark if needed.
8. How would real patient data (PHI) be handled?
   Private encrypted bucket (already used), least-privilege roles, a
   Gold-only dashboard, audit logging, and de-identification before
   analytics. This project uses no PHI.
9. Why is the same-day gap excluded?
   Admission on the discharge day is probably a transfer, not a
   readmission. It is shown separately (288 cases).
10. What are the known weaknesses?
   Flag coding is an assumption, no brand-new sample test, no MFA yet,
   no cross-sample readmissions.
11. What do you do if a run fails?
   A failure email is sent and the run ends in a Fail state; fix the
   cause and upload raw/_DONE again.
12. How is access controlled?
   Least-privilege roles; the dashboard has a guard that refuses
   Bronze, Silver, raw and quarantine tables.
