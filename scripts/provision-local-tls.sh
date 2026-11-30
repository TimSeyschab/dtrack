#!/usr/bin/env bash
set -euo pipefail
umask 077

dir=${POC_LOCAL_DIR:-.local}
host=${DTRACK_HOST:-dtrack.localhost}
secret=${DTRACK_TLS_SECRET:-dtrack-tls}
mkdir -p "$dir"
if [[ ! -s "$dir/tls.crt" || ! -s "$dir/tls.key" ]]; then
  openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 90 \
    -subj "/CN=$host" -addext "subjectAltName=DNS:$host" \
    -keyout "$dir/tls.key" -out "$dir/tls.crt" 2>/dev/null
fi
openssl x509 -in "$dir/tls.crt" -noout -checkhost "$host" -checkend 0 >/dev/null
kubectl --context "${KUBE_CONTEXT:-kind-dtrack-poc}" -n dependency-track \
  create secret tls "$secret" --cert="$dir/tls.crt" --key="$dir/tls.key" \
  --dry-run=client -o yaml |
  kubectl --context "${KUBE_CONTEXT:-kind-dtrack-poc}" apply --server-side \
    --field-manager=dtrack-poc-tls -f -
