# Report, Part 1 (DRAFT - review CHECK lines)

File: docs/report_part1.md
What it does: first half of the project report (objective, data,
architecture, method per layer, orchestration).

## 1. Objective
Build a Healthcare Data Lakehouse and Reporting System on AWS. Raw
Medicare claims are loaded, cleaned, modelled and reported through a
repeatable, automated pipeline with proven data quality.

## 2. Data
CMS DE-SynPUF synthetic Medicare claims, Samples 1-3 (2008-2010).
Five tables: beneficiary summary, inpatient claims, outpatient claims,
prescription drug events, carrier claims. 24 raw CSV files.
The data is synthetic, so the KPIs show the method, not clinical
findings. No real patient data (PHI) is used.

## 3. Architecture

    raw CSV (S3 raw/)
        |  Athena CTAS / INSERT INTO
        v
    BRONZE (S3 bronze/, Parquet, all text)
      + source_file, load_ts, batch_id, sample_id
        |  type casting, de-duplication, 21 quality rules
        v
    SILVER (silver/, typed)      QUARANTINE (quarantine/)
      passing rows               failing rows + rule_id + reason
        |  star schema + KPI tables
        v
    GOLD (gold/)
      dimensions, fact tables, stay-level table, 3 KPI tables,
      data-quality results
        |  Athena (workgroup lakehouse)
        v
    DASHBOARD (Streamlit + Plotly, reads Gold only)

    Orchestration: upload raw/_DONE -> S3 notification -> Lambda
    lakehouse-trigger -> Step Functions lakehouse-pipeline ->
    Lambdas lakehouse-run-sql and lakehouse-check -> SNS email.

Services: S3, Athena, Glue Data Catalog (metadata only), Lambda,
Step Functions, SNS, IAM, S3 event notifications.
Region ap-southeast-2. One private bucket, public access blocked,
AES256 encryption. Athena workgroup has a 10 GB scan limit.

## 4. Method, layer by layer

### 4.1 Bronze
Raw CSVs become Parquet with every column kept as text, so nothing is
lost or guessed at load time. Four columns are added: source_file,
load_ts, batch_id (b001, b002, b003, one per sample) and sample_id.
Sample 1 is a CREATE TABLE AS SELECT; later samples are INSERT INTO.
Proof: Bronze row counts equal raw row counts (15 of 15).

### 4.2 Silver
- Types are cast by column-name patterns (dates, integers, decimals).
- Duplicates are removed with sample_id in the key.
- Each row gets the first of 21 quality rules it fails (rule_id and
  reason_text). All rules have severity reject.
- Passing rows go to silver_<table>; failing rows to quarantine_<table>.
- A claim is rejected for dates only if it lies entirely outside
  2008-2010 or has no usable date.
Proof: silver + quarantine + removed duplicates = bronze (15 of 15).
No duplicates and no orphan claims were found.

### 4.3 Gold
- gold_dim_date and gold_dim_beneficiary (11 chronic-condition flags
  and condition_count).
- Fact tables per claim type: inpatient, outpatient, carrier.
- gold_inpatient_stay_flags: claims of one beneficiary with the same
  admission date are merged into a stay; the previous discharge is
  found with LAG; gap in days and readmission flags are computed.
- gold_kpi_readmission, gold_kpi_length_of_stay,
  gold_kpi_cost_by_condition_count, and gold_dq_results.
Proof: Gold row counts and payment totals match Silver (total
3,785,546,860 dollars).

## 5. Orchestration
State machine lakehouse-pipeline runs: 5 Bronze incremental inserts,
5 Silver builds, Silver checks (reconciliation and a quality gate that
stops the run if more than 5 percent of a table is quarantined),
10 Gold tables, Gold checks, then a success email.
Any failure sends a failure email and ends in a Fail state.
- lakehouse-run-sql: reads a SQL file from S3, drops the table, empties
  only its silver/, quarantine/ or gold/ folder (never raw/ or bronze/)
  and rebuilds it. INSERT INTO files run as they are.
- lakehouse-check: runs a checks SQL file; raises an error if any
  value is not true.
- lakehouse-trigger: starts the state machine when raw/_DONE is
  uploaded; skips if a run is already RUNNING.
Roles follow least privilege. A full run succeeded in about 5 minutes.

## 6. Why Athena SQL instead of Spark on Glue
AWS Glue jobs are blocked on the project account, so every
transformation is Athena SQL. PowerShell scripts generate the SQL,
which is stored in sql/ and in s3://<bucket>/scripts/sql/. Benefits:
no cluster to manage, pay per scan, results are plain SQL that is easy
to review. Limit: no Spark features such as UDFs or streaming.
CHECK: guide has not yet confirmed that Athena SQL is accepted.
