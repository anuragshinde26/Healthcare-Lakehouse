# Healthcare Data Lakehouse and Reporting System on AWS

CDAC Big Data Analytics major project. Synthetic Medicare claims (CMS DE-SynPUF, Samples 1-3)
flow through Bronze, Silver and Gold layers on AWS (S3, Glue PySpark, Athena) and feed a KPI dashboard.
The data is synthetic: results demonstrate a method, not real clinical findings.

## Team and ownership
| Area | Owner |
|---|---|
| glue_jobs/, orchestration/, scripts/, sql/, config/, docs/gold_schema.md | Anurag |
| prototype/, dashboard/, rules/, docs/data_dictionary, docs/kpi_specs.md, docs/report/ | Raj |
| tests/ | Shared |

## Pipeline
raw CSV (S3) -> Lambda trigger -> Step Functions -> Bronze (Parquet, all text)
-> Silver (typed, deduplicated, rules applied, bad rows to quarantine) -> Gold (star schema, KPIs)
-> Glue Data Catalog -> Athena -> dashboard.

## S3 layout (bucket name is in config/settings.yaml)
raw/<table>/sample=<n>/      bronze/<table>/      silver/<table>/
quarantine/<table>/          gold/<table>/        athena-results/      scripts/

Tables: beneficiary_summary, inpatient_claims, outpatient_claims, carrier_claims, prescription_drug_events.

## Contracts between Anurag and Raj
1. Naming and folder layout (this README and config/tables.yaml)
2. rules/quality_rules.csv (Raj writes, Anurag codes)
3. docs/kpi_specs.md plus prototype/expected/ (Raj writes, Anurag implements and compares)
4. docs/gold_schema.md plus a read-only Athena user for Raj (Anurag publishes)

## Rules for everyone
- Never commit access keys, passwords or data files. See .gitignore.
- Each person uses their own AWS user. Never share a login.
- When a contract changes, edit the file and tell the other person the same day.

## Local setup (prototype and dashboard)
    python -m venv .venv
    .\.venv\Scripts\Activate.ps1
    pip install -r requirements.txt
