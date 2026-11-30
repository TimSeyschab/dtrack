#!/usr/bin/env bash
set -euo pipefail

cluster=dtrack-poc
registry=dtrack-poc-registry
image=docker.io/library/registry:3.0.0@sha256:6c5666b861f3505b116bb9aa9b25175e71210414bd010d92035ff64018f9457e

nodes=$(kind get nodes --name "$cluster")
if ! docker container inspect "$registry" >/dev/null 2>&1; then
  docker run -d --restart unless-stopped --network kind --name "$registry" \
    --publish 127.0.0.1:5500:5000 "$image" >&2
fi
docker start "$registry" >/dev/null
address=$(docker inspect -f '{{(index .NetworkSettings.Networks "kind").IPAddress}}' "$registry")
test -n "$address"
while IFS= read -r node; do
  docker exec "$node" mkdir -p /etc/containerd/certs.d/localhost:5500
  docker exec -i "$node" sh -c 'cat > /etc/containerd/certs.d/localhost:5500/hosts.toml' <<TOML
[host."http://$registry:5000"]
  capabilities = ["pull", "resolve"]
TOML
done <<< "$nodes"
printf 'registry_proxies = ["localhost:5500=%s:5000"]\n' "$address"
