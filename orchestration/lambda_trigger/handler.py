"""Lambda: runs when a file lands in raw/ and starts the pipeline. TODO.

Reads the S3 event, works out the table and sample from the object key
(raw/<table>/sample=<n>/<file>), builds a batch ID, then starts the Step Functions state machine.
Should ignore keys outside raw/ to avoid loops.
"""


def lambda_handler(event, context):
    # TODO parse event["Records"][0]["s3"]["object"]["key"], start the state machine with boto3
    return {"status": "not implemented"}
