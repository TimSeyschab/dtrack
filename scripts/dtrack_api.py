"""Shared Dependency-Track API and Kubernetes client for the PoC scripts."""

import json
import os
from pathlib import Path
import ssl
import subprocess
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import Request, urlopen

LOCAL = Path(os.environ.get("POC_LOCAL_DIR", ".local"))
PASSWORD_FILE = LOCAL / "admin-password"
URL = os.environ.get("DTRACK_URL", "https://dtrack.localhost:8443").rstrip("/")
CONTEXT = os.environ.get("KUBE_CONTEXT", "kind-dtrack-poc")


class ApiError(Exception):
    def __init__(self, path, status):
        super().__init__(f"Dependency-Track {path}: HTTP {status}")
        self.status = status


class DependencyTrack:
    def __init__(self):
        if urlsplit(URL).scheme != "https":
            raise ValueError("DTRACK_URL must use verified HTTPS")
        cert = os.environ.get("DTRACK_CA_FILE", str(LOCAL / "tls.crt"))
        self.ssl = ssl.create_default_context(cafile=cert or None)
        self.token = None

    def request(self, path, method="GET", data=None, *, form=False, key=None, query=None):
        headers = {}
        if key:
            headers["X-Api-Key"] = key
        elif self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        body = None
        if data is not None:
            headers["Content-Type"] = (
                "application/x-www-form-urlencoded" if form else "application/json"
            )
            body = (urlencode(data) if form else json.dumps(data)).encode()
        suffix = "?" + urlencode(query) if query else ""
        request = Request(f"{URL}/api/v1/{path}{suffix}", body, headers, method=method)
        try:
            with urlopen(request, context=self.ssl, timeout=30) as response:
                payload = response.read()
                if not payload:
                    return None
                if "json" in response.headers.get("Content-Type", ""):
                    return json.loads(payload)
                return payload.decode().strip()
        except HTTPError as error:
            raise ApiError(path, error.code) from None
        except URLError:
            raise RuntimeError(f"Unable to reach Dependency-Track at {URL} over verified HTTPS") from None

    def login(self, password):
        self.token = self.request(
            "user/login", "POST", {"username": "admin", "password": password}, form=True
        )

    def pages(self, path, query=None):
        page = 1
        while True:
            items = self.request(path, query={**(query or {}), "pageSize": 100, "pageNumber": page})
            yield from items
            if len(items) < 100:
                return
            page += 1


def kubectl(*args, data=None):
    command = ["kubectl", "--context", CONTEXT, *args]
    return subprocess.run(command, input=data, text=True, check=True, stdout=subprocess.PIPE).stdout


def protected_value(path):
    if path.stat().st_mode & 0o077:
        raise ValueError(f"{path} must have permissions 0600 or stricter")
    return path.read_text().strip()
