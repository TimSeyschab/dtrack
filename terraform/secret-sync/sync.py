"""Synchronize only the application credentials with the Kubernetes API."""

import json
from pathlib import Path
import ssl
import sys
import time
from urllib.error import URLError
from urllib.request import Request, urlopen

ACCOUNT = Path("/var/run/secrets/kubernetes.io/serviceaccount")
READY = Path("/tmp/ready")
TLS = ssl.create_default_context(cafile=str(ACCOUNT / "ca.crt"))


def secret_path(namespace, name):
    return f"/api/v1/namespaces/{namespace}/secrets/{name}"


def request(path, patch=None):
    headers = {"Authorization": f"Bearer {(ACCOUNT / 'token').read_text().strip()}"}
    body = None
    if patch is not None:
        headers["Content-Type"] = "application/json-patch+json"
        body = json.dumps(patch).encode()
    req = Request(
        f"https://kubernetes.default.svc{path}", data=body, headers=headers,
        method="GET" if patch is None else "PATCH",
    )
    with urlopen(req, context=TLS, timeout=10) as response:
        return json.load(response)


source_ns, source_name, target_ns, target_name = sys.argv[1:]
source_path = secret_path(source_ns, source_name)
target_path = secret_path(target_ns, target_name)
READY.unlink(missing_ok=True)
while True:
    try:
        source = request(source_path).get("data") or {}
        needed = {key: source[key] for key in ("username", "password")}
        if not all(needed.values()):
            raise ValueError("application credentials are empty")
        target = request(target_path)
        if target.get("data") != needed:
            request(target_path, [
                {"op": "test", "path": "/metadata/resourceVersion",
                 "value": target["metadata"]["resourceVersion"]},
                {"op": "add", "path": "/data", "value": needed},
            ])
            print("Application credentials synchronized")
        READY.touch()
    except (URLError, TimeoutError, ValueError, KeyError) as error:
        READY.unlink(missing_ok=True)
        print(f"Waiting for credential synchronization ({type(error).__name__} {getattr(error, 'code', '')})")
    time.sleep(10)
