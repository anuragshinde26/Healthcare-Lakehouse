# File: prototype/kpi_prototype.py
# What it does: independent check of the Gold inpatient KPIs for Sample 1. It reads the raw
#   CSV files directly with DuckDB (no AWS, no Silver or Gold tables), applies the same rules
#   and definitions, and prints readmission and length-of-stay numbers to compare with Gold.
# How to run: python prototype\kpi_prototype.py
# Definitions: stay = all inpatient rows of one beneficiary with the same admission date;
#   readmission = admission 0-30 days after the previous discharge; headline rate excludes
#   a same-day gap. Rules mirror rules/quality_rules.csv (IP_001 to IP_006).
import duckdb
from pathlib import Path

D = Path(r"C:\Healthcare_Data")
def find(name):
    hits = list(D.rglob(name))
    if not hits:
        raise SystemExit(f"missing file: {name} under {D}")
    return hits[0]
IP = find("DE1_0_2008_to_2010_Inpatient_Claims_Sample_1.csv")
BENE = [find(f"DE1_0_{y}_Beneficiary_Summary_File_Sample_1.csv") for y in (2008, 2009, 2010)]
for f in [IP] + BENE:
    if not f.exists():
        raise SystemExit(f"missing file: {f}")

bene_list = ", ".join("'" + p.as_posix() + "'" for p in BENE)
base = f"""
WITH bene AS (
  SELECT DISTINCT nullif(trim(DESYNPUF_ID), '') AS id
  FROM read_csv([{bene_list}], all_varchar = true)
),
raw AS (
  SELECT
    nullif(trim(DESYNPUF_ID), '') AS id,
    nullif(trim(CLM_ID), '') AS clm_id,
    nullif(trim(SEGMENT), '') AS seg,
    CAST(try_strptime(nullif(trim(CLM_FROM_DT), ''), '%Y%m%d') AS DATE) AS from_dt,
    CAST(try_strptime(nullif(trim(CLM_ADMSN_DT), ''), '%Y%m%d') AS DATE) AS adm,
    CAST(try_strptime(nullif(trim(NCH_BENE_DSCHRG_DT), ''), '%Y%m%d') AS DATE) AS dis,
    nullif(trim(CLM_PMT_AMT), '') AS pmt_txt
  FROM read_csv('{IP.as_posix()}', all_varchar = true)
),
dedup AS (
  SELECT *, try_cast(pmt_txt AS DECIMAL(12,2)) AS pmt,
         row_number() OVER (PARTITION BY id, clm_id, seg) AS rn
  FROM raw
),
valid AS (
  SELECT * FROM dedup
  WHERE rn = 1
    AND id IS NOT NULL AND clm_id IS NOT NULL
    AND adm IS NOT NULL
    AND NOT coalesce(dis < adm, false)
    AND NOT (pmt_txt IS NOT NULL AND coalesce(pmt, -1) < 0)
    AND NOT coalesce(NOT (coalesce(dis, from_dt) >= DATE '2008-01-01'
                          AND coalesce(from_dt, adm) <= DATE '2010-12-31'), true)
    AND id IN (SELECT id FROM bene)
)
"""

q_readmit = base + """
, stays AS (
  SELECT id, adm, max(dis) AS dis, min(clm_id) AS clm_id FROM valid GROUP BY id, adm
),
flags AS (
  SELECT *, date_diff('day', lag(dis) OVER (PARTITION BY id ORDER BY adm, dis, clm_id), adm) AS gap
  FROM stays
)
SELECT year(adm) AS admission_year,
       count(*) AS stays,
       count_if(gap BETWEEN 0 AND 30) AS readmissions,
       count_if(gap = 0) AS same_day,
       round(count_if(gap BETWEEN 1 AND 30) * 1.0 / count(*), 4) AS rate_excl_same_day
FROM flags
WHERE year(adm) BETWEEN 2008 AND 2010
GROUP BY 1 ORDER BY 1
"""

q_los = base + """
SELECT year(adm) AS admission_year, count(*) AS claims, count(dis) AS with_los,
       round(avg(date_diff('day', adm, dis)), 3) AS avg_los
FROM valid
WHERE year(adm) BETWEEN 2008 AND 2010
GROUP BY 1 ORDER BY 1
"""

con = duckdb.connect()
for title, q in (("readmission (sample 1)", q_readmit), ("length of stay (sample 1)", q_los)):
    cur = con.execute(q)
    print("==", title, "==")
    print("|".join(c[0] for c in cur.description))
    for row in cur.fetchall():
        print("|".join(str(v) for v in row))

