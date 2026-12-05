# File: orchestration/lambda/run_athena_sql.py
# What it does: AWS Lambda that runs one SQL file stored in S3 (scripts/sql/...) in Athena.
#   For every CREATE TABLE statement it first drops the table and empties its output folder,
#   so a re-run rebuilds the table cleanly. It waits for each query and raises an error if
#   Athena fails, which lets Step Functions stop the run.
# Safety: it only deletes inside silver/, quarantine/ and gold/ (never raw/ or bronze/).
# Input: {"sql_key": "scripts/sql/gold/gold_dim_date.sql"}   Environment variable: BUCKET
import os
import re
import time
import boto3

ATHENA = boto3.client("athena")
S3 = boto3.client("s3")
BUCKET = os.environ["BUCKET"]
WORKGROUP = "lakehouse"
DATABASE = "lakehouse"
SAFE_PREFIXES = ("silver/", "quarantine/", "gold/")


def run_query(sql):
    qid = ATHENA.start_query_execution(
        QueryString=sql,
        WorkGroup=WORKGROUP,
        QueryExecutionContext={"Database": DATABASE},
    )["QueryExecutionId"]
    while True:
        status = ATHENA.get_query_execution(QueryExecutionId=qid)["QueryExecution"]["Status"]
        if status["State"] in ("SUCCEEDED", "FAILED", "CANCELLED"):
            break
        time.sleep(3)
    if status["State"] != "SUCCEEDED":
        raise RuntimeError("Athena " + status["State"] + ": " + status.get("StateChangeReason", ""))
    return qid


def clean_prefix(prefix):
    if not prefix.startswith(SAFE_PREFIXES) or not prefix.endswith("/") or prefix.count("/") < 2:
        raise ValueError("refusing to delete prefix: " + prefix)
    paginator = S3.get_paginator("list_objects_v2")
    for page in paginator.paginate(Bucket=BUCKET, Prefix=prefix):
        keys = [{"Key": obj["Key"]} for obj in page.get("Contents", [])]
        if keys:
            S3.delete_objects(Bucket=BUCKET, Delete={"Objects": keys})


def split_sql(text):
    lines = [ln for ln in text.splitlines() if not ln.strip().startswith("--")]
    return [part.strip() for part in "\n".join(lines).split(";") if part.strip()]


def handler(event, context):
    key = event["sql_key"]
    if not key.startswith("scripts/sql/") or not key.endswith(".sql"):
        raise ValueError("sql_key must be a .sql file under scripts/sql/")
    text = S3.get_object(Bucket=BUCKET, Key=key)["Body"].read().decode("utf-8")
    finished = []
    for stmt in split_sql(text):
        create = re.match(r"CREATE\s+TABLE\s+([A-Za-z0-9_]+)", stmt, re.IGNORECASE)
        if create:
            run_query("DROP TABLE IF EXISTS " + create.group(1))
            loc = re.search(r"external_location\s*=\s*'s3://([^/]+)/([^']+)'", stmt, re.IGNORECASE)
            if loc:
                if loc.group(1) != BUCKET:
                    raise ValueError("unexpected bucket in external_location")
                clean_prefix(loc.group(2))
        finished.append(run_query(stmt))
    return {"sql_key": key, "statements_run": len(finished), "query_ids": finished}
