# Dashboard notes (DRAFT)

File: docs/dashboard_notes.md
What it does: explains what the dashboard shows, how it gets its data,
how to run it and how to check it.

## Purpose
An interactive Streamlit + Plotly app that shows the Gold-layer KPIs:
readmissions, length of stay, cost by chronic-condition count,
population and data quality. The data is synthetic (CMS DE-SynPUF
Samples 1-3, 2008-2010), so it shows the method, not clinical findings.

## How it gets data
- It reads only Gold tables, through Athena (workgroup lakehouse).
- A guard in dashboard/data.py refuses any table starting with
  bronze_, silver_, raw_ or quarantine_.
- Query results are cached for one hour. The sidebar has a refresh button.
- It uses the local AWS login of the person running it.

## Files
| File | Role |
|---|---|
| dashboard/app.py | Overview: KPI cards, readmission trend, cost by condition count, key findings, pipeline strip |
| dashboard/data.py | Athena access and cached Gold queries |
| dashboard/ui.py | Styling, sidebar filters, chart helpers |
| dashboard/pages/1_Readmissions.py | Trend, what is counted, days between stays, heatmap, data |
| dashboard/pages/2_Length_of_stay.py | By year, diagnosis group explorer |
| dashboard/pages/3_Cost_and_conditions.py | Average cost, where the money goes, concentration |
| dashboard/pages/4_Population.py | Condition prevalence, age bands |
| dashboard/pages/5_Data_quality.py | Every rule explained, plus gold_dq_results |
| dashboard/pages/6_About.py | Pipeline, limits, KPI definitions |
| .streamlit/config.toml | Theme |
| dashboard/requirements.txt | Python packages |

## Sidebar filters
Samples (1, 2, 3), years (2008-2010), show samples separately, refresh.

## How to run
    cd C:\lakehouse-project
    streamlit run dashboard\app.py
(or python -m streamlit run dashboard\app.py)

## Expected check
Deselect Samples 2 and 3, years 2008-2010:
- 66,333 stays, 6,414 readmissions, 9.7 percent (headline)
- Including same-day gaps: 6,702 readmissions, 10.1 percent
- Same-day gaps card: 288

## Limits to state in the viva
- Synthetic data: no clinical conclusions.
- Headline readmission rate excludes same-day gaps (probably transfers).
- Chronic-condition flag coding (1 = present, 2 = no) is an assumption.
- Readmission is measured within the same sample only.
- CHECK: dashboard runs on one login only (no second user was created).
