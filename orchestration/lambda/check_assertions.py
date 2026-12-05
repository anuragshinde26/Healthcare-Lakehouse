# File: orchestration/lambda/check_assertions.py
# What it does: AWS Lambda that runs a SQL "checks" file from S3 (scripts/sql/checks/...) in Athena.
#   Every query must return one row of true/false values. If any value is not true the function
#   raises AssertionError, which makes Step Functions stop the run and send the failure email.
# Input: {"sql_key": "scripts/sql/checks/gold_checks.sql"}   Environment variable: BUCKET
import os
import time
import boto3

ATHENA = boto3.client("athena")
S3 = boto3.client("s3")
BUCKET = os.environ["BUCKET"]


def run_query(sql):
    qid = ATHENA.start_query_execution(
        QueryString=sql,
        WorkGroup="lakehouse",
        QueryExecutionContext={"Database": "lakehouse"},
    )["QueryExecutionId"]
    while True:
        status = ATHENA.get_query_execution(QueryExecutionId=qid)["QueryExecution"]["Status"]
        if status["State"] in ("SUCCEEDED", "FAILED", "CANCELLED"):
            break
        time.sleep(3)
    if status["State"] != "SUCCEEDED":
        raise RuntimeError("Athena " + status["State"] + ": " + status.get("StateChangeReason", ""))
    return qid


def split_sql(text):
    lines = [ln for ln in text.splitlines() if not ln.strip().startswith("--")]
    return [part.strip() for part in "\n".join(lines).split(";") if part.strip()]


def handler(event, context):
    key = event["sql_key"]
    if not key.startswith("scripts/sql/checks/") or not key.endswith(".sql"):
        raise ValueError("sql_key must be a .sql file under scripts/sql/checks/")
    text = S3.get_object(Bucket=BUCKET, Key=key)["Body"].read().decode("utf-8")
    results = []
    for stmt in split_sql(text):
        rows = ATHENA.get_query_results(QueryExecutionId=run_query(stmt))["ResultSet"]["Rows"]
        names = [c.get("VarCharValue") for c in rows[0]["Data"]]
        values = [c.get("VarCharValue") for c in rows[1]["Data"]]
        results.extend(zip(names, values))
    failed = [name for name, value in results if value != "true"]
    if failed:
        raise AssertionError("checks failed: " + ", ".join(failed))
    return {"sql_key": key, "checks_passed": len(results)}
