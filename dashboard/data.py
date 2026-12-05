# File: dashboard/data.py
# What it does: reads the Gold tables from Athena for the dashboard. Only Gold tables are
#   allowed (the guard refuses Bronze, Silver, raw and quarantine). Results are cached for
#   one hour; the sidebar button "Refresh data" clears the cache.
import time
from pathlib import Path

import boto3
import pandas as pd
import streamlit as st

REGION = "ap-southeast-2"
WORKGROUP = "lakehouse"
DATABASE = "lakehouse"
ROOT = Path(__file__).resolve().parents[1]
RULES_PATH = ROOT / "rules" / "quality_rules.csv"
KPI_DOC = ROOT / "docs" / "kpi_specs.md"
TEXT_COLS = {"dx_group", "rule_id", "reason_text", "table_name"}
BLOCKED = ("bronze_", "silver_", "raw_", "quarantine_")
COND = [
    "alzheimer", "chf", "chronic_kidney", "cancer", "copd", "depression",
    "diabetes", "ischemic_heart", "osteoporosis", "ra_oa", "stroke_tia",
]
COND_NAMES = {
    "alzheimer": "Alzheimer's or dementia",
    "chf": "Heart failure",
    "chronic_kidney": "Chronic kidney disease",
    "cancer": "Cancer",
    "copd": "COPD (lung disease)",
    "depression": "Depression",
    "diabetes": "Diabetes",
    "ischemic_heart": "Ischemic heart disease",
    "osteoporosis": "Osteoporosis",
    "ra_oa": "Rheumatoid arthritis / osteoarthritis",
    "stroke_tia": "Stroke or TIA",
}


@st.cache_resource
def athena_client():
    return boto3.client("athena", region_name=REGION)


@st.cache_data(ttl=3600, show_spinner="Reading Gold tables from Athena...")
def query(sql):
    if any(word in sql for word in BLOCKED):
        raise ValueError("The dashboard may read Gold tables only.")
    ath = athena_client()
    qid = ath.start_query_execution(
        QueryString=sql,
        WorkGroup=WORKGROUP,
        QueryExecutionContext={"Database": DATABASE},
    )["QueryExecutionId"]
    while True:
        state = ath.get_query_execution(QueryExecutionId=qid)["QueryExecution"]["Status"]
        if state["State"] in ("SUCCEEDED", "FAILED", "CANCELLED"):
            break
        time.sleep(1)
    if state["State"] != "SUCCEEDED":
        raise RuntimeError(state.get("StateChangeReason", state["State"]))
    cols, rows = None, []
    pages = ath.get_paginator("get_query_results").paginate(QueryExecutionId=qid)
    for page in pages:
        for row in page["ResultSet"]["Rows"]:
            vals = [c.get("VarCharValue") for c in row["Data"]]
            if cols is None:
                cols = vals
            else:
                rows.append(vals)
    df = pd.DataFrame(rows, columns=cols)
    for c in df.columns:
        if c in TEXT_COLS:
            continue
        try:
            df[c] = pd.to_numeric(df[c])
        except (ValueError, TypeError):
            pass
    return df


def load(sql):
    try:
        return query(sql)
    except Exception as err:
        st.error("Could not read the Gold tables from Athena: " + str(err)[:300])
        st.info("Check your AWS login (run: aws sts get-caller-identity) and reload.")
        st.stop()


def readmission():
    return load("SELECT * FROM gold_kpi_readmission ORDER BY 1, 2")


def length_of_stay():
    return load("SELECT * FROM gold_kpi_length_of_stay")


def cost():
    return load("SELECT * FROM gold_kpi_cost_by_condition_count ORDER BY 1, 2, 3")


def quality():
    return load("SELECT * FROM gold_dq_results")


def gaps():
    return load(
        "SELECT sample_id, admission_year, gap_days, count(*) AS stays "
        "FROM gold_inpatient_stay_flags WHERE gap_days BETWEEN 0 AND 90 "
        "GROUP BY 1, 2, 3 ORDER BY 1, 2, 3"
    )


def prevalence():
    sums = ", ".join("sum(cond_" + c + ") AS " + c for c in COND)
    return load(
        "SELECT sample_id, bene_year, count(*) AS beneficiaries, " + sums
        + " FROM gold_dim_beneficiary GROUP BY 1, 2 ORDER BY 1, 2"
    )


def ages():
    return load(
        "SELECT sample_id, bene_year, "
        "CAST(floor(age_in_year / 10.0) * 10 AS integer) AS age_band, "
        "count(*) AS beneficiaries, round(avg(condition_count), 3) AS avg_conditions "
        "FROM gold_dim_beneficiary GROUP BY 1, 2, 3 ORDER BY 1, 2, 3"
    )
