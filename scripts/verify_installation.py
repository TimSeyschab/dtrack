"""Compare the running Kubernetes inventory with Dependency-Track's active projects."""

import argparse
from datetime import datetime, timezone
import json
import os
import re
import sys
from urllib.parse import quote

from dtrack_api import ApiError, DependencyTrack, PASSWORD_FILE, kubectl, protected_value

DIGEST = re.compile(r"sha256:[0-9a-f]{64}$")
POD_STATES = ("containerStatuses", "initContainerStatuses", "ephemeralContainerStatuses")


def image_identity(raw, declared=""):
    reference = raw.split("://", 1)[-1]
    digest_match = DIGEST.fullmatch(reference.rsplit("@", 1)[-1])
    if not digest_match:
        return reference
    digest = digest_match.group()
    repository = reference.split("@", 1)[0] if "@" in reference else declared.split("@", 1)[0]
    if not repository:
        return digest
    if ":" in repository.rsplit("/", 1)[-1]:
        repository = repository.rsplit(":", 1)[0]
    first = repository.split("/", 1)[0]
    if "/" not in repository or not ("." in first or ":" in first or first == "localhost"):
        repository = "docker.io/" + repository
    if repository.startswith("index.docker.io/"):
        repository = repository.replace("index.docker.io/", "docker.io/", 1)
    if repository.startswith("docker.io/") and repository.count("/") == 1:
        repository = repository.replace("docker.io/", "docker.io/library/", 1)
    return f"{repository}@{digest}"


def running_inventory():
    inventory = {}
    without_image_id = []
    pods = json.loads(kubectl("get", "pods", "-A", "-o", "json"))["items"]
    for pod in pods:
        metadata = pod["metadata"]
        team = metadata.get("labels", {}).get("team") or None
        for group in POD_STATES:
            for status in pod.get("status", {}).get(group, []):
                if "running" not in status.get("state", {}):
                    continue
                raw_id = status.get("imageID") or ""
                use = {
                    "pod": f"{metadata['namespace']}/{metadata['name']}",
                    "container": status["name"], "image": status.get("image"), "team": team,
                    "runtime_image_id": raw_id,
                    "runtime_id_is_bare_digest": bool(DIGEST.fullmatch(raw_id.split("://", 1)[-1])),
                }
                if raw_id:
                    identity = image_identity(raw_id, status.get("image") or "")
                    inventory.setdefault(identity, []).append(use)
                else:
                    without_image_id.append(use)
    return inventory, without_image_id


def tag_names(project):
    return {tag["name"] for tag in project.get("tags", [])}


def coverage(projects, inventory, cluster):
    by_image = {}
    for project in projects:
        tags = tag_names(project)
        if f"kubernetes-cluster={cluster}" not in tags:
            continue
        for tag in tags:
            if tag.startswith("raw-image-id="):
                identity = image_identity(tag.removeprefix("raw-image-id="))
                by_image.setdefault(identity, []).append({
                    "name": project["name"], "version": project.get("version"),
                    "uuid": project["uuid"], "tags": sorted(tags),
                    "critical": (project.get("metrics") or {}).get("critical"),
                })
    known = inventory.keys() & by_image.keys()
    unassigned = sum(all(not c["team"] for c in uses) for uses in inventory.values())
    partly_unassigned = sum(any(not c["team"] for c in uses) for uses in inventory.values())
    return {
        "running_images": len(inventory),
        "covered_images": len(known),
        "coverage_percent": round(100 * len(known) / len(inventory), 2) if inventory else 0,
        "images_without_any_team": unassigned,
        "images_with_at_least_one_unlabeled_use": partly_unassigned,
        "percent_without_any_team": round(100 * unassigned / len(inventory), 2) if inventory else 0,
        "percent_with_at_least_one_unlabeled_use": (
            round(100 * partly_unassigned / len(inventory), 2) if inventory else 0
        ),
        "missing_projects": {image: inventory[image] for image in sorted(inventory.keys() - by_image.keys())},
        "active_projects_without_running_image": {
            image: by_image[image] for image in sorted(by_image.keys() - inventory.keys())
        },
        "matched_projects": {image: by_image[image] for image in sorted(known)},
    }


def demo_validation(api, args):
    project = api.request("project/lookup", query={"name": args.demo_project, "version": args.version})
    project_id = quote(project["uuid"], safe="")
    tags = tag_names(project)
    components = list(api.pages(f"component/project/{project_id}"))
    packages = sorted({item.get("purl", "") for item in components if item.get("purl")})
    critical_findings = [
        item["vulnerability"] for item in api.pages(f"finding/project/{project_id}")
        if item["vulnerability"].get("severity") == "CRITICAL"
    ]
    critical = sorted({item["vulnId"] for item in critical_findings})
    critical_cves = {vuln_id for vuln_id in critical if vuln_id.startswith("CVE-")}
    critical_cves.update(
        alias["cveId"] for item in critical_findings for alias in item.get("aliases", [])
        if alias.get("cveId")
    )
    violations = list(api.pages(f"violation/project/{project_id}"))
    matching_violations = [
        item for item in violations
        if (item.get("policyCondition") or {}).get("subject") == "SEVERITY"
        and (item.get("policyCondition") or {}).get("operator") == "IS"
        and (item.get("policyCondition") or {}).get("value") == "CRITICAL"
        and ((item["policyCondition"].get("policy") or {}).get("name") == "Severity = CRITICAL")
    ]
    detected_rpm = any(p.startswith("pkg:rpm/") and "java-17-amazon-corretto-headless" in p for p in packages)
    detected_maven = any(p.startswith("pkg:maven/org.apache.commons/commons-lang3@3.19.0") for p in packages)
    expected_tags = {"team=demo-team", f"kubernetes-cluster={args.cluster_id}"}
    active = project.get("active", True)
    checks = {
        "expected_active_status": active != args.inactive,
        "runtime_rpm": detected_rpm,
        "maven_dependency": detected_maven,
        "expected_tags": (expected_tags <= tags if not args.inactive
                          else f"kubernetes-cluster={args.cluster_id}" not in tags),
    }
    if args.fixture:
        checks.update({
            "fixture_component": any("org.apache.logging.log4j/log4j-core@2.14.1" in p for p in packages),
            "expected_critical_cve": "CVE-2021-44228" in critical_cves,
            "critical_policy_violation": bool(matching_violations),
        })
    return {
        "name": project["name"], "version": project.get("version"), "uuid": project["uuid"],
        "active": active, "tags": sorted(tags), "checks": checks,
        "matching_packages": [p for p in packages if any(
            term in p for term in ("corretto", "commons-lang3", "log4j")
        )],
        "critical_ids": critical,
        "critical_finding_count": len(critical_findings),
        "critical_cve_ids": sorted(critical_cves),
        "matching_policy_violations": len(matching_violations),
    }


def resource_snapshot():
    nodes = json.loads(kubectl("get", "nodes", "-o", "json"))["items"]
    rows = []
    for node in nodes:
        name = node["metadata"]["name"]
        summary = json.loads(kubectl("get", "--raw", f"/api/v1/nodes/{name}/proxy/stats/summary"))
        for pod in summary["pods"]:
            for container in pod.get("containers", []):
                nanocores = container.get("cpu", {}).get("usageNanoCores")
                working_bytes = container.get("memory", {}).get("workingSetBytes")
                rows.append({
                    "namespace": pod["podRef"]["namespace"], "pod": pod["podRef"]["name"],
                    "container": container["name"],
                    "cpu_millicores": round(nanocores / 1e6, 2) if nanocores is not None else None,
                    "memory_working_set_mib": round(working_bytes / 2**20, 2) if working_bytes is not None else None,
                })
    return sorted(rows, key=lambda row: (row["namespace"], row["pod"], row["container"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cluster-id", default=os.environ.get("DTRACK_CLUSTER_ID", "dtrack-poc"))
    parser.add_argument("--coverage-threshold", type=float, default=95)
    parser.add_argument("--demo-project", default="localhost:5500/java-demo")
    parser.add_argument("--team", help="Filter the ranked portfolio by the value of the team tag")
    parser.add_argument("--version")
    parser.add_argument("--inactive", action="store_true")
    parser.add_argument("--fixture", action="store_true")
    parser.add_argument("--resources", action="store_true")
    args = parser.parse_args()
    if (args.inactive or args.fixture) and not args.version:
        parser.error("--inactive and --fixture require --version")
    api = DependencyTrack()
    api.login(protected_value(PASSWORD_FILE))
    inventory, without_image_id = running_inventory()
    projects = list(api.pages("project", {"excludeInactive": "true"}))
    snapshot = coverage(projects, inventory, args.cluster_id)
    snapshot["running_containers_without_image_id"] = without_image_id
    portfolio = [
        {"name": p["name"], "version": p.get("version"), "uuid": p["uuid"],
         "critical": (p.get("metrics") or {}).get("critical"), "tags": sorted(tag_names(p))}
        for p in projects
        if f"kubernetes-cluster={args.cluster_id}" in tag_names(p)
        and (not args.team or f"team={args.team}" in tag_names(p))
    ]
    portfolio.sort(key=lambda p: (p["critical"] is None, -(p["critical"] or 0), p["name"], p["version"] or ""))
    report = {
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "coverage": snapshot,
        "portfolio_ranked_by_critical": portfolio,
    }
    accepted = (
        bool(inventory) and not without_image_id
        and 100 * snapshot["covered_images"] >= args.coverage_threshold * len(inventory)
    )
    if args.version:
        try:
            demo = demo_validation(api, args)
        except ApiError as exc:
            if exc.status != 404:
                raise
            demo = {"name": args.demo_project, "version": args.version, "checks": {"project_found": False}}
        report["demo"] = demo
        accepted = accepted and all(demo["checks"].values())
    if args.resources:
        report["resources"] = resource_snapshot()
    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0 if accepted else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ApiError, RuntimeError, ValueError, OSError) as exc:
        sys.exit(str(exc))
