# File: rules/README.md
What this folder is: the data quality rules.

- quality_rules_draft.csv = my DRAFT placeholder rules (Anurag), written in the agreed
  contract-2 format: rule_id, table, check, columns, severity, reason_text.
- Raj replaces it with the final quality_rules.csv. Keep the rule_id values if possible.
- severity "reject" = the row goes to quarantine; "warn" = the row stays in Silver but is logged.
- At the moment every rule is "reject".
