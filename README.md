# Dependency-Track auf kind

Dependency-Track 5.2.2 mit CloudNativePG, Mittwald Replicator und sbom-operator. Der Operator lädt CycloneDX-SBOMs über Workload Identity Federation hoch.

## Installieren

- Werkzeuge: Docker, kind, kubectl, Terraform ≥ 1.12, Make, Bash, OpenSSL, jq, curl und flock.
- Für einen neuen Cluster Ports 8443 (UI/API) und 5500 (Demo-Registry) auf Loopback freihalten.
- Das [initiale Admin-Passwort](https://www.dependencytrack.org/download/) in einer Datei mit Modus 0600 hinterlegen. Optional `GITHUB_TOKEN_FILE` für GitHub Advisories setzen.

```bash
umask 077
export POC_LOCAL_DIR="$PWD/.local"
mkdir -p -m 700 "$POC_LOCAL_DIR"
export KUBECONFIG="$POC_LOCAL_DIR/kubeconfig"
export KUBE_CONTEXT=kind-dtrack-poc
export DTRACK_INITIAL_PASSWORD_FILE=/pfad/zur/passwortdatei

kind create cluster --config kind/cluster.yaml --kubeconfig "$KUBECONFIG" --wait 120s
make install
make plan
```

[Dependency-Track öffnen](https://localhost:8443). `$POC_LOCAL_DIR/tls.crt` als lokalen Vertrauensanker verwenden. Das generierte Admin-Passwort liegt in `$POC_LOCAL_DIR/admin-password`.

| Befehl | Zweck |
| --- | --- |
| `make cluster-install` | Traefik, CNPG-Operator und Replicator als eigenständige Cluster-Basis installieren. |
| `make dependency-track-install` | Bei vorhandener Cluster-Basis PostgreSQL, Dependency-Track, Bootstrap und Konfiguration bereitstellen. |
| `make plan` | Alle drei Terraform-States nach dem Bootstrap prüfen. Für einen Teilbereich `make cluster-plan` oder `make dependency-track-plan` verwenden. |

## Java-Demo prüfen

```bash
kind/registry.sh > "$POC_LOCAL_DIR/registry.tfvars"
export TF_VAR_registry_proxies=$(sed -n 's/^registry_proxies = //p' "$POC_LOCAL_DIR/registry.tfvars")
TF_VAR_scan_schedule='* * * * *' make dependency-track-install

docker build -t localhost:5500/java-demo:1.0.0 demo/java
docker push localhost:5500/java-demo:1.0.0
kubectl apply -f demo/java/deployment.yaml
kubectl -n demo rollout status deployment/java-demo

# Sobald Scan und BOM-Verarbeitung abgeschlossen sind
scripts/verify-installation.sh --version 1.0.0
```

- Für vollständige kind-Systemimage-Abdeckung vor der Messung `python3 kind/prepare-system-images.py --kubeconfig "$KUBECONFIG"` ausführen. Die Kubernetes-API ist dabei kurz unterbrochen.
- Die Abnahme verwendet Python 3. Danach `make dependency-track-install` ohne Scan-Override ausführen, um zum stündlichen Scan zurückzukehren.

## Rückbau

```bash
kubectl delete namespace demo --ignore-not-found
make destroy           # Anwendung, Datenbank und Anwendungs-Namespaces
make cluster-destroy   # Cluster-Komponenten, falls sie ebenfalls weg sollen
kind delete cluster --name dtrack-poc --kubeconfig "$KUBECONFIG"
# Falls die Demo-Registry angelegt wurde
docker rm -f dtrack-poc-registry
```

Die Dependency-Track-API muss bis zum Ende von `make destroy` erreichbar bleiben, da Terraform zuerst die Anwendungskonfiguration entfernt.

[Betrieb und State-Migration](docs/configuration.md) · [WIF prüfen](docs/workload-identity-federation.md) · [Testergebnisse](docs/test-results.md)
