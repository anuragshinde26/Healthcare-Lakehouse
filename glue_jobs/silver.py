"""Silver job: trustworthy data. TODO: implement after data_dictionary and quality_rules.csv are ready.

Reads  bronze/<table>/
Writes silver/<table>/       rows that pass every 'reject' rule
       quarantine/<table>/   rows that fail, with rule_id and reason_text columns

Steps:
 1. Cast columns to real types using config/tables.yaml (dates, amounts, integers).
 2. Drop duplicates on the table's key columns plus sample_id.
 3. Apply each rule in rules/quality_rules.csv; failing rows get rule_id and reason_text.
 4. Log rows read, passed and quarantined (common.log_count). Silver + quarantine must equal Bronze.

Job arguments: --BUCKET --TABLE --SAMPLE --BATCH_ID
"""
