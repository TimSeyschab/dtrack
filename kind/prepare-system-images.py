#!/usr/bin/env python3
"""Refresh registry identities for the preloaded images of a single-node kind PoC."""

import argparse
from collections import Counter
import json
import os
import re
import subprocess
import time


NAMESPACES = {"kube-system", "local-path-storage"}
BARE_DIGEST = re.compile(r"sha256:[0-9a-f]{64}")
REGISTRY_DIGEST = re.compile(r"[^@]+@sha256:[0-9a-f]{64}")
ARCH_ALIAS = re.compile(r"(registry\.k8s\.io/kube-[^:]+)-(amd64|arm64)(:.*)")


def system_containers(kube):
    pods = json.loads(subprocess.check_output(
        [*kube, "get", "pods", "-A", "-o", "json"], stderr=subprocess.PIPE
    ))["items"]
    for pod in pods:
        metadata = pod["metadata"]
        namespace = metadata["namespace"]
        if namespace not in NAMESPACES or metadata.get("deletionTimestamp"):
            continue
        references = {container["name"]: container["image"] for container in pod["spec"]["containers"]}
        for status in pod.get("status", {}).get("containerStatuses", []):
            if "running" in status.get("state", {}):
                yield metadata, references[status["name"]], status


def prepare(cluster, kubeconfig):
    kube = ["kubectl", "--kubeconfig", kubeconfig, "--context", f"kind-{cluster}", "--request-timeout=8s"]
    nodes = json.loads(subprocess.check_output([*kube, "get", "nodes", "-o", "json"]))["items"]
    kind_nodes = subprocess.check_output(["kind", "get", "nodes", "--name", cluster], text=True).splitlines()
    if len(nodes) != 1 or len(kind_nodes) != 1:
        raise ValueError("This procedure requires a single-node kind cluster")
    node = kind_nodes[0]
    if nodes[0]["spec"].get("providerID") != f"kind://docker/{cluster}/{node}":
        raise ValueError("The Kubernetes context does not match the Docker kind node")
    cri = ["docker", "exec", node, "crictl"]

    for namespace, workload in (
        ("kube-system", "deployment/coredns"),
        ("kube-system", "daemonset/kindnet"),
        ("kube-system", "daemonset/kube-proxy"),
        ("local-path-storage", "deployment/local-path-provisioner"),
    ):
        subprocess.run([*kube, "-n", namespace, "rollout", "status", workload, "--timeout=120s"], check=True)
    subprocess.run(
        [*kube, "-n", "kube-system", "wait", "pod", "-l", "tier=control-plane",
         "--for=condition=Ready", "--timeout=120s"],
        check=True,
    )

    pending = [
        (metadata, image, status)
        for metadata, image, status in system_containers(kube)
        if BARE_DIGEST.fullmatch(status.get("imageID") or "")
    ]
    for image, image_id in sorted({(image, status["imageID"]) for _, image, status in pending}):
        # kind also preloads architecture-suffixed aliases for the Kubernetes images.
        registry_image = ARCH_ALIAS.sub(r"\1\3", image)
        subprocess.run([*cri, "pull", registry_image], check=True, timeout=120)
        info = json.loads(subprocess.check_output([*cri, "inspecti", image]))["status"]
        if info["id"] != image_id or not info.get("repoDigests"):
            raise ValueError(f"{registry_image} did not resolve to the preloaded image {image_id}")

    pod_targets = {}
    for metadata, _, status in pending:
        pod_targets[(metadata["namespace"], metadata["name"])] = (metadata, status)
    for (namespace, name), (metadata, status) in sorted(
        pod_targets.items(), key=lambda entry: entry[0][1].startswith("kube-apiserver-")
    ):
        if "kubernetes.io/config.mirror" in metadata.get("annotations", {}):
            container = status["containerID"].removeprefix("containerd://")
            subprocess.run([*cri, "stop", "--timeout", "20", container], check=True, timeout=40)
        else:
            subprocess.run([*kube, "-n", namespace, "delete", "pod", name, "--wait=false"], check=True)

    if not pending:
        print("System images already have registry references")
        return
    expected = Counter((metadata["namespace"], image) for metadata, image, _ in pending)
    deadline = time.monotonic() + 180
    while time.monotonic() < deadline:
        try:
            containers = list(system_containers(kube))
        except subprocess.CalledProcessError:
            time.sleep(2)
            continue
        resolved = Counter(
            (metadata["namespace"], image)
            for metadata, image, status in containers
            if status["ready"] and REGISTRY_DIGEST.fullmatch(status.get("imageID") or "")
        )
        if all(resolved[key] >= count for key, count in expected.items()):
            print(f"Verified registry references for {sum(expected.values())} system containers")
            return
        time.sleep(2)
    raise RuntimeError("System containers did not become ready with registry references")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cluster", default="dtrack-poc")
    parser.add_argument("--kubeconfig", default=os.environ.get("KUBECONFIG"))
    args = parser.parse_args()
    if not args.kubeconfig:
        parser.error("--kubeconfig or KUBECONFIG is required")
    try:
        prepare(args.cluster, args.kubeconfig)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        parser.exit(1, f"{error}\n")
