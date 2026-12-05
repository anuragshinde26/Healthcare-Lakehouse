# File: orchestration/lambda_trigger/handler.py
# What it does: starts the lakehouse-pipeline state machine when the marker
#   file raw/_DONE is uploaded. Any other key is ignored. If a run is already
#   in progress, it skips (two runs at once would rebuild the same tables).
import logging
import os
from urllib.parse import unquote_plus

import boto3

log = logging.getLogger()
log.setLevel(logging.INFO)
sfn = boto3.client("stepfunctions")
MARKER_KEY = "raw/_DONE"


def lambda_handler(event, context):
    arn = os.environ["STATE_MACHINE_ARN"]
    keys = [unquote_plus(r["s3"]["object"]["key"])
            for r in event.get("Records", []) if "s3" in r]
    if MARKER_KEY not in keys:
        log.info("Ignored keys: %s", keys)
        return {"status": "ignored"}
    running = sfn.list_executions(
        stateMachineArn=arn, statusFilter="RUNNING", maxResults=1
    )["executions"]
    if running:
        log.info("Skipped: a pipeline run is already in progress")
        return {"status": "skipped"}
    resp = sfn.start_execution(stateMachineArn=arn, input="{}")
    name = resp["executionArn"].split(":")[-1]
    log.info("Started execution %s", name)
    return {"status": "started", "execution": name}
