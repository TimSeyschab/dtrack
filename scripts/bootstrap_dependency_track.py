"""Configure Dependency-Track v4 via the API and publish the operator credential."""

import base64
import fcntl
import json
import os
from pathlib import Path
import secrets
import sys

from dtrack_api import ApiError, DependencyTrack, LOCAL, PASSWORD_FILE, kubectl, protected_value

TEAM = "sbom-operator"
PERMISSIONS = {"BOM_UPLOAD", "VIEW_PORTFOLIO", "PORTFOLIO_MANAGEMENT"}
POLICY = "Severity = CRITICAL"
CONDITION = {"subject": "SEVERITY", "operator": "IS", "value": "CRITICAL"}


def admin_login(api):
    if not PASSWORD_FILE.exists():
        with PASSWORD_FILE.open("x") as handle:
            handle.write(secrets.token_urlsafe(36) + "\n")
    password = protected_value(PASSWORD_FILE)
    try:
        api.login(password)
    except ApiError as error:
        if error.status not in (401, 403):
            raise
        api.request("user/forceChangePassword", "POST", {
            "username": "admin", "password": "admin",
            "newPassword": password, "confirmPassword": password,
        }, form=True)
        api.login(password)


def configure_sources(api):
    group = "vuln-source"
    current = {
        item["propertyName"]: item.get("propertyValue")
        for item in api.request("configProperty") if item["groupName"] == group
    }
    settings = {
        "nvd.enabled": "true",
        "nvd.api.enabled": "true",
        "github.advisories.enabled": "true",
        "google.osv.enabled": os.environ.get("OSV_ECOSYSTEMS", "Maven"),
    }
    changed = False
    for name, value in settings.items():
        if current.get(name) != value:
            api.request("configProperty", "POST", {
                "groupName": group, "propertyName": name, "propertyValue": value,
            })
            changed = True
    for name, variable in (
        ("nvd.api.key", "NVD_API_KEY_FILE"),
        ("github.advisories.access.token", "GITHUB_TOKEN_FILE"),
    ):
        path = os.environ.get(variable)
        if path:
            value = protected_value(Path(path))
            if not value:
                raise ValueError(f"{variable} points to an empty file")
            # Encrypted NVD keys are masked by the GET endpoint.
            if current.get(name) != value:
                api.request("configProperty", "POST", {
                    "groupName": group, "propertyName": name, "propertyValue": value,
                })
                changed = True
        elif name.startswith("github") and not current.get(name):
            print("GitHub Advisories is enabled and awaits a token (GITHUB_TOKEN_FILE).")
    return changed


def configure_policy(api):
    policy = next((p for p in api.pages("policy") if p["name"] == POLICY), None)
    if not policy:
        policy = api.request("policy", "PUT", {
            "name": POLICY, "operator": "ALL", "violationState": "FAIL",
            "onlyLatestProjectVersion": False,
        })
    if not policy.get("global") or policy.get("violationState") != "FAIL" or policy.get("onlyLatestProjectVersion"):
        raise ValueError(f"Existing policy {POLICY!r} must apply globally to all versions with state FAIL")
    conditions = policy.get("policyConditions") or []
    if conditions:
        if len(conditions) != 1 or any(conditions[0].get(k) != v for k, v in CONDITION.items()):
            raise ValueError(f"Existing policy {POLICY!r} has other conditions")
    else:
        api.request(f"policy/{policy['uuid']}/condition", "PUT", CONDITION)


def configure_operator(api):
    name = os.environ.get("DTRACK_PARENT_PROJECT", "dtrack-poc-images")
    version = "1"
    try:
        parent = api.request("project/lookup", query={"name": name, "version": version})
    except ApiError as error:
        if error.status != 404:
            raise
        parent = api.request("project", "PUT", {
            "name": name, "version": version, "classifier": "APPLICATION", "active": True,
        })

    team = next((t for t in api.pages("team") if t["name"] == TEAM), None)
    if not team:
        team = api.request("team", "PUT", {"name": TEAM})
    team_id = team["uuid"]
    team = api.request(f"team/{team_id}")
    existing = {p["name"] for p in team.get("permissions") or []}
    if existing - PERMISSIONS:
        raise ValueError(f"The {TEAM} team has unexpected permissions: {sorted(existing - PERMISSIONS)}")
    for permission in sorted(PERMISSIONS - existing):
        api.request(f"permission/{permission}/team/{team_id}", "POST")
    current = api.request(f"team/{team_id}")
    granted = {p["name"] for p in current.get("permissions") or []}
    if granted != PERMISSIONS:
        raise ValueError(f"The {TEAM} team has unexpected permissions: {sorted(granted)}")
    print(f"Verified {TEAM} permissions: {', '.join(sorted(granted))}")

    namespace = "sbom-operator"
    secret_name = os.environ.get("DTRACK_API_KEY_SECRET", "dtrack-sbom-api")
    present = kubectl("-n", namespace, "get", "secret", secret_name, "--ignore-not-found", "-o", "json")
    stored = json.loads(present)["data"] if present else {}
    key = base64.b64decode(stored.get("api-key", "")).decode()
    if key:
        try:
            api.request("project", key=key, query={"pageSize": 1})
        except ApiError as error:
            if error.status not in (401, 403):
                raise
            key = ""
    if not key:
        key = api.request(f"team/{team_id}/key", "PUT")["key"]
        api.request("project", key=key, query={"pageSize": 1})
    source = {"api-key": key, "parent-project-uuid": parent["uuid"]}
    encoded = {k: base64.b64encode(v.encode()).decode() for k, v in source.items()}
    if encoded != stored:
        kubectl("apply", "--server-side", "--field-manager=dtrack-poc-bootstrap", "-f", "-", data=json.dumps({
            "apiVersion": "v1", "kind": "Secret",
            "metadata": {"name": secret_name, "namespace": namespace},
            "type": "Opaque", "data": encoded,
        }))
        if present:
            kubectl("-n", namespace, "rollout", "restart", "deployment/sbom-operator")


def main():
    os.umask(0o077)
    LOCAL.mkdir(parents=True, exist_ok=True)
    with (LOCAL / "bootstrap.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        api = DependencyTrack()
        admin_login(api)
        changed = configure_sources(api)
        configure_policy(api)
        configure_operator(api)
        if changed:
            print("Vulnerability source settings changed. Restart the API pod to start the configured startup mirrors.")
        print(f"Bootstrap complete. Admin password file: {PASSWORD_FILE}")


if __name__ == "__main__":
    try:
        main()
    except (ApiError, RuntimeError, ValueError, OSError) as exc:
        sys.exit(str(exc))
