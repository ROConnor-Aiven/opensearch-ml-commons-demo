#!/usr/bin/env python3
"""Produce each record in data/daily_status.json to Aiven Kafka via the Kafka REST API.

Key:   the record's "id" (a string)
Value: the whole record (a JSON object)

Env (or .env): KAFKA_URL (REST endpoint, e.g. https://host:port), KAFKA_USERNAME, KAFKA_PASSWORD
Usage: kafka_ingestion.py [--topic talk-docs] [--dry-run]
"""

import argparse
import base64
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

from local_model import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
CORPUS_PATH = ROOT / "data" / "daily_status.json"
DEFAULT_TOPIC = "talk-docs"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--topic", default=DEFAULT_TOPIC)
    parser.add_argument("--dry-run", action="store_true", help="print the request body without sending")
    args = parser.parse_args()

    load_dotenv()

    documents = json.loads(CORPUS_PATH.read_text())
    if isinstance(documents, dict):
        documents = [documents]

    # JSON embedded format: key and value are both JSON; key is a JSON string.
    records = [{"key": str(doc["id"]), "value": doc} for doc in documents]
    payload = json.dumps({"records": records}).encode()

    if args.dry_run:
        print(json.dumps({"records": records}, indent=2))
        return

    base_url = os.getenv("KAFKA_URL")
    username = os.getenv("KAFKA_USERNAME")
    password = os.getenv("KAFKA_PASSWORD")
    if not (base_url and username and password):
        sys.exit("KAFKA_URL, KAFKA_USERNAME and KAFKA_PASSWORD must be set")

    url = f"{base_url.rstrip('/')}/topics/{args.topic}"
    auth = base64.b64encode(f"{username}:{password}".encode()).decode()

    req = urllib.request.Request(
        url,
        data=payload,
        headers={
            "Content-Type": "application/vnd.kafka.json.v2+json",
            "Accept": "application/vnd.kafka.v2+json",
            "Authorization": f"Basic {auth}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req) as resp:
            body = json.loads(resp.read().decode())
    except urllib.error.HTTPError as e:
        sys.exit(f"HTTP {e.code} from {url}:\n{e.read().decode()}")

    # Per-record results: {"offsets": [{"partition", "offset"} | {"error_code", "error"}]}
    failed = False
    for record, result in zip(records, body.get("offsets", [])):
        if result.get("error_code"):
            failed = True
            print(f"FAILED key={record['key']}: {result.get('error')}", file=sys.stderr)
        else:
            print(f"Produced key={record['key']} -> {args.topic} "
                  f"partition={result['partition']} offset={result['offset']}")
    if failed:
        sys.exit(1)


if __name__ == "__main__":
    main()
