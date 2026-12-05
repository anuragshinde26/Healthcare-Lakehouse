# File: docs/hand_check.md
# What it does: hand verification of the readmission logic for 8 Sample 1 beneficiaries (21 stays). Raw rows: tests/results/hand_check_raw.txt. Gold rows: tests/results/hand_check_gold.txt.

Method: for each stay that has a previous stay, I subtracted the previous discharge date (from the raw CSV) from the admission date by counting days, and compared the result and the readmission flag (gap 0 to 30 days) with Gold. Beneficiary shown as the last 6 characters of the ID.

| Beneficiary | Stay admission date | Previous discharge (raw) | Gap by hand (days) | Gold gap_days | Same? |
|-|-|-|-|-|-|
| 104F72 | 2009-12-07 | 2009-06-15 | 175 | 175 | yes |
| 29BC11 | 2009-01-19 | 2008-04-23 | 271 | 271 | yes |
| 62898F | 2009-08-31 | 2009-04-18 | 135 | 135 | yes |
| 62898F | 2009-09-17 | 2009-09-02 | 15 | 15 | yes |
| 62898F | 2010-06-26 | 2009-09-20 | 279 | 279 | yes |
| E5C844 | 2008-12-30 | 2008-09-28 | 93 | 93 | yes |
| E5C844 | 2009-01-26 | 2009-01-04 | 22 | 22 | yes |
| BA3E35 | 2009-09-05 | 2009-07-26 | 41 | 41 | yes |
| BA3E35 | 2009-09-09 | 2009-09-15 | -6 | -6 | yes |
| BA3E35 | 2009-09-17 | 2009-09-10 | 7 | 7 | yes |
| 985B16 | 2009-05-24 | 2009-05-15 | 9 | 9 | yes |
| 3E91AF | 2008-04-26 | 2008-04-26 | 0 | 0 | yes |
| 199FBE | 2008-12-28 | 2008-12-28 | 0 | 0 | yes |

The 8 first stays (no previous stay, so no gap) were also checked: admission and discharge dates are identical in raw and Gold.

Edge cases:
- Same-day gaps (3E91AF, 199FBE): gap 0, flagged as readmission and as same-day (probably a transfer). The headline rate excludes them.
- Overlapping stay (BA3E35): the stay 2009-09-09 to 2009-09-10 lies inside the stay 2009-09-05 to 2009-09-15. Gold gives it gap -6 and no readmission. Gold compares each stay with the previous stay by admission date. The next stay (2009-09-17) therefore has gap 7 (against 2009-09-10), not 2 (against 2009-09-15). Both are readmissions, so the flag is the same here. This rule choice is documented for review.

Conclusion: 21 stays checked (13 with a gap, 8 first stays). 21 of 21 dates matched raw, 13 of 13 gaps matched, 6 of 6 readmission flags matched. Limit: every stay in this sample is a single claim, so the merging of claims with the same admission date is not covered here (it is covered by the DuckDB prototype).

Reviewed by Raj: (name and date)
