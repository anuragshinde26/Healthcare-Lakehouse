# File: rules/README.md
What this folder is: the data quality rules.

- quality_rules.csv = the rules applied in Silver (contract 2 format: rule_id, table, check, columns, severity, reason_text). The same rules are coded in scripts/build_silver.ps1.
- severity "reject" = the row goes to quarantine with its rule_id and reason; "warn" = kept in Silver but logged. Every rule is currently "reject".
- A CSV file cannot hold comments, so notes about the rules live here and in docs/kpi_specs.md.
