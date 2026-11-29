"""Remove ONLY the exact TCP 22 rule open to 0.0.0.0/0 from opted-in security groups."""
import json
import logging
import os

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ec2 = boto3.client("ec2")
sns = boto3.client("sns")

TAG_KEY = os.environ.get("OPT_IN_TAG_KEY", "AutoRemediate")
TAG_VALUE = os.environ.get("OPT_IN_TAG_VALUE", "true")
TOPIC_ARN = os.environ.get("SNS_TOPIC_ARN", "")


def log(**fields):
    logger.info(json.dumps(fields, default=str))


def extract_group_id(event):
    detail = event.get("detail", {})
    if event.get("source") == "aws.config":
        return detail.get("resourceId"), "config"
    params = detail.get("requestParameters") or {}
    return params.get("groupId"), "cloudtrail"


def notify(subject, message):
    if not TOPIC_ARN:
        return
    sns.publish(TopicArn=TOPIC_ARN, Subject=subject[:100], Message=json.dumps(message, default=str))


def handler(event, context):
    group_id, path = extract_group_id(event)
    event_time = event.get("time")

    if not group_id or not str(group_id).startswith("sg-"):
        log(action="ignored", reason="no security group id", path=path)
        return {"status": "ignored"}

    try:
        sg = ec2.describe_security_groups(GroupIds=[group_id])["SecurityGroups"][0]
    except ClientError as err:
        log(action="error", group_id=group_id, path=path, error=str(err))
        return {"status": "error"}

    tags = {t["Key"]: t["Value"] for t in sg.get("Tags", [])}
    if tags.get(TAG_KEY) != TAG_VALUE:
        log(action="skipped", reason="group not opted in", group_id=group_id, path=path)
        return {"status": "skipped"}

    open_ssh = any(
        perm.get("IpProtocol") == "tcp"
        and perm.get("FromPort") == 22
        and perm.get("ToPort") == 22
        and any(r.get("CidrIp") == "0.0.0.0/0" for r in perm.get("IpRanges", []))
        for perm in sg.get("IpPermissions", [])
    )
    if not open_ssh:
        log(action="no_match", group_id=group_id, path=path)
        return {"status": "no_match"}

    ec2.revoke_security_group_ingress(
        GroupId=group_id,
        IpPermissions=[
            {
                "IpProtocol": "tcp",
                "FromPort": 22,
                "ToPort": 22,
                "IpRanges": [{"CidrIp": "0.0.0.0/0"}],
            }
        ],
    )
    result = {
        "action": "revoked",
        "group_id": group_id,
        "rule": "tcp/22 from 0.0.0.0/0",
        "path": path,
        "event_time": event_time,
        "request_id": context.aws_request_id,
    }
    log(**result)
    notify("SHIELD: open SSH rule removed", result)
    return {"status": "revoked"}
