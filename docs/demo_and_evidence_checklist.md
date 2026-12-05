# Demo and evidence checklist (DRAFT)

File: docs/demo_and_evidence_checklist.md
What it does: what to show in the demo, what evidence to save, and the
order of the last steps before the teardown.

## Demo order (about 5 minutes)
1. Run .\scripts\project_health_check.ps1 (all PASS).
2. Show the S3 folders: raw, bronze, silver, quarantine, gold.
3. Show the Step Functions run graph (succeeded run).
4. Open the dashboard: Overview, Readmissions, Data quality pages.
5. Show the sidebar check numbers (66,333 / 6,414 / 9.7 percent).
6. Optional live trigger: upload raw/_DONE, show the run starting.
   Only do this if you have time; a run takes about 5 minutes.

## Evidence to save BEFORE the teardown
Save in C:\lakehouse-evidence (outside the repo). Screenshots show
the account number in the console header: hide or crop it before
putting any image in the report or the repo.
- [ ] Health check output (all PASS)
- [ ] Step Functions: succeeded run graph and the failed test run
- [ ] S3 bucket folder view
- [ ] Athena: list of tables, one KPI query result
- [ ] Lambda list (3 functions)
- [ ] SNS success email and failure email
- [ ] Budget page and spend to date (fills the CHECK in report part 2)
- [ ] Dashboard: every page, with the sidebar numbers visible
- [ ] Credit expiry date from the Billing page

## Order of the last steps
1. Review all CHECK lines: grep CHECK in docs\*.md
2. Demo done, evidence saved.
3. git status clean and pushed.
4. Teardown dry run, read the list.
5. Teardown real (type the confirmation phrase).
6. Delete the AWS access key (IAM > Anurag-admin > Security
   credentials). Do this last, because the CLI stops working after it.
