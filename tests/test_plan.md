# Test plan (proof checklist)
| # | Test | Expected | Result | Evidence |
|---|---|---|---|---|
| 1 | Silver rows + quarantined rows = Bronze rows, each table | equal | | tests/results/ |
| 2 | Readmission hand-checked for several beneficiaries | matches Gold | | |
| 3 | Second sample loaded as a new batch | no duplicates | | |
| 4 | Gold KPIs vs prototype/expected | match on agreed slice | | |
| 5 | Dashboard reads only Gold | confirmed | | |
| 6 | All AWS resources deleted after demo | none left | | |
