# CS Vuln Demo: 認証なしで公開された「社内向け」顧客検索API（ダミー）
import csv
import io
import json
import os

import boto3

s3 = boto3.client("s3")


def handler(event, context):
    params = event.get("queryStringParameters") or {}
    q = params.get("q", "")

    obj = s3.get_object(Bucket=os.environ["DATA_BUCKET"], Key=os.environ["DATA_KEY"])
    rows = list(csv.DictReader(io.StringIO(obj["Body"].read().decode("utf-8"))))
    hits = [r for r in rows if q in r["name"] or q in r["email"]][:20] if q else rows[:5]

    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json; charset=utf-8"},
        "body": json.dumps({"count": len(hits), "customers": hits}, ensure_ascii=False),
    }
