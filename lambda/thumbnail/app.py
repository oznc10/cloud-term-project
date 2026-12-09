"""Thumbnail Lambda.

Triggered by S3 when a photo is uploaded to  uploads/<item-id>.<ext>.
1. downloads the photo
2. makes a 320 px JPEG thumbnail with Pillow -> thumbnails/<item-id>.jpg
3. tells the Azure API about it (cross-cloud call), proving its identity with
   a shared secret kept in AWS Secrets Manager.
"""
import io
import json
import os
import urllib.parse
import urllib.request

import boto3
from PIL import Image, ImageOps

s3 = boto3.client("s3")
secrets = boto3.client("secretsmanager")

CALLBACK_URL = os.environ["CALLBACK_URL"]
CALLBACK_SECRET_ARN = os.environ["CALLBACK_SECRET_ARN"]
THUMBNAIL_PREFIX = os.environ.get("THUMBNAIL_PREFIX", "thumbnails/")
MAX_SIZE = (320, 320)

_secret_cache = None


def callback_secret():
    """Read the shared secret once per container (Lambda reuses containers)."""
    global _secret_cache
    if _secret_cache is None:
        _secret_cache = secrets.get_secret_value(SecretId=CALLBACK_SECRET_ARN)["SecretString"]
    return _secret_cache


def make_thumbnail(data: bytes):
    img = Image.open(io.BytesIO(data))
    img = ImageOps.exif_transpose(img)  # respect phone camera rotation
    img.thumbnail(MAX_SIZE)
    if img.mode != "RGB":
        img = img.convert("RGB")
    out = io.BytesIO()
    img.save(out, format="JPEG", quality=85)
    return out.getvalue(), img.size


def notify_api(item_id, original_key, thumb_key, size):
    body = json.dumps({
        "itemId": item_id,
        "originalKey": original_key,
        "thumbnailKey": thumb_key,
        "width": size[0],
        "height": size[1],
    }).encode()
    req = urllib.request.Request(
        CALLBACK_URL,
        data=body,
        method="POST",
        headers={"Content-Type": "application/json", "X-Callback-Secret": callback_secret()},
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        print(f"API answered {resp.status} for item {item_id}")


def handler(event, context):
    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"]
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])
        item_id = os.path.splitext(os.path.basename(key))[0]
        print(f"New upload: s3://{bucket}/{key} (item {item_id})")

        original = s3.get_object(Bucket=bucket, Key=key)["Body"].read()
        thumb_bytes, size = make_thumbnail(original)

        thumb_key = f"{THUMBNAIL_PREFIX}{item_id}.jpg"
        s3.put_object(Bucket=bucket, Key=thumb_key, Body=thumb_bytes, ContentType="image/jpeg")
        print(f"Thumbnail written: {thumb_key} {size}")

        notify_api(item_id, key, thumb_key, size)

    return {"processed": len(event.get("Records", []))}
