"""Reconciliation check (proof checklist item 1). TODO.

For each table and sample: rows in bronze == rows in silver + rows in quarantine.
Exit with an error if any table does not balance; the workflow stops before Gold.
"""
