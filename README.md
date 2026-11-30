# Dependency-Track mit automatischer SBOM-Erfassung auf Kubernetes

Der PoC installiert Dependency-Track 4.14.7 mit CloudNativePG und einem clusterweiten SBOM Operator. Terraform verwaltet die Kubernetes-Infrastruktur. Ein Bootstrap über die Dependency-Track-API konfiguriert Admin-Zugang, Schwachstellenquellen, Policy und die Identität des Operators.

## Voraussetzungen

- Docker mit BuildKit, kind 0.31.0, kubectl 1.35, Terraform ab 1.12.0 innerhalb der 1.x-Reihe, Bash, Python 3.10+, OpenSSL und curl.
- Als Ausgangspunkt 12 GiB nutzbarer RAM für Docker/Kubernetes, mindestens 4 CPU-Kerne und 25 GiB freier Speicher. Der API-Server reserviert 8 GiB. Live-Messwerte des kleineren Testprofils stehen im [Testbericht](docs/test-results.md).
- Ausgehender Zugriff auf Helm-Repositories, die Container-Registries, Maven Central, Amazon-Linux-Repositories und die konfigurierten Schwachstellenquellen. Ports 8443 und 5500 werden auf dem Host an Loopback gebunden.
- Ein GitHub-Token für den Abgleich über GitHub GraphQL. Ein NVD-API-Key ist optional und beschleunigt den initialen Abgleich. Token als Dateien mit Modus 0600 außerhalb des Repositorys übergeben.

## Bereitstellung auf kind

Befehle vom Repository-Verzeichnis ausführen.

```bash
umask 077
mkdir -p .local
export KUBECONFIG="$PWD/.local/kubeconfig"
export KUBE_CONTEXT=kind-dtrack-poc
kind create cluster --config kind/cluster.yaml --kubeconfig "$KUBECONFIG" --wait 120s
kubectl --context "$KUBE_CONTEXT" get nodes
python3 kind/prepare-system-images.py --kubeconfig "$KUBECONFIG"

kind/registry.sh > .local/kind.tfvars
printf 'kubeconfig = "%s"\nkube_context = "%s"\n' "$KUBECONFIG" "$KUBE_CONTEXT" >> .local/kind.tfvars
ROOT=provisioning/dependency-track
terraform -chdir="$ROOT" init -lockfile=readonly
terraform -chdir="$ROOT" validate
terraform -chdir="$ROOT" apply -var-file="$PWD/.local/kind.tfvars"

scripts/provision-local-tls.sh
curl -fsS --retry 8 --retry-all-errors --cacert .local/tls.crt https://dtrack.localhost:8443/health/ready
scripts/bootstrap-dependency-track.sh
kubectl --context "$KUBE_CONTEXT" -n dependency-track rollout restart statefulset/dependency-track-api-server
kubectl --context "$KUBE_CONTEXT" -n dependency-track rollout status statefulset/dependency-track-api-server
kubectl --context "$KUBE_CONTEXT" -n sbom-operator rollout status deployment/sbom-operator
terraform -chdir="$ROOT" plan -detailed-exitcode -var-file="$PWD/.local/kind.tfvars"
```

Der Bootstrap legt das generierte Admin-Passwort in `.local/admin-password` ab. In der Oberfläche [Dependency-Track öffnen](https://dtrack.localhost:8443) und mit Benutzer `admin` anmelden. Für den Browser das lokal erzeugte Zertifikat `.local/tls.crt` als vertrauenswürdig importieren oder ein bereits vertrautes Zertifikat hinterlegen. Standardmäßig ist das lokale Zertifikat 90 Tage gültig. Für TLS-Prüfungen mit curl stets `--cacert` verwenden.

Das kind-Hilfsskript lädt die vorinstallierten Systemimages erneut aus den Originalregistries und verifiziert, dass ihre Image-Config-Digests gleich bleiben. Anschließend startet es die betroffenen Systemcontainer neu, damit die Runtime vollständige Registry-Referenzen meldet. Der Schritt ist für einen frisch erstellten Single-Node-kind-PoC gedacht. Die Kubernetes-API ist während ihres Neustarts kurz unterbrochen.

Für GitHub Advisories vor dem Bootstrap `GITHUB_TOKEN_FILE` exportieren. Für NVD steht optional `NVD_API_KEY_FILE` zur Verfügung. Den Neustart des API-Servers nach Änderung der Quellen durchführen, damit die geplanten Startaufgaben mit der neuen Konfiguration ausgeführt werden. Der Operator ist erst nach Übergabe seines API-Schlüssels und der Parent-UUID bereit. Ausführliche Einstellungen stehen in [Konfiguration](docs/configuration.md).

## Java-Deployment und Abnahme

```bash
docker build -t localhost:5500/java-demo:1.0.0 demo/java
docker push localhost:5500/java-demo:1.0.0
kubectl --context "$KUBE_CONTEXT" apply -f demo/java/deployment.yaml
kubectl --context "$KUBE_CONTEXT" -n demo rollout status deployment/java-demo

# Nach einem abgeschlossenen Scan und nach Verarbeitung der BOM
scripts/verify-installation.sh --version 1.0.0 --resources > .local/java-v1.json

docker build --build-arg MAVEN_PROFILE=cve-fixture   -t localhost:5500/java-demo:1.0.1-fixture demo/java
docker push localhost:5500/java-demo:1.0.1-fixture
kubectl --context "$KUBE_CONTEXT" -n demo set image deployment/java-demo java-demo=localhost:5500/java-demo:1.0.1-fixture
kubectl --context "$KUBE_CONTEXT" -n demo rollout status deployment/java-demo

# Nach Scan, Schwachstellenabgleich und Analyse
scripts/verify-installation.sh --version 1.0.1-fixture --fixture --resources > .local/java-fixture.json

kubectl --context "$KUBE_CONTEXT" -n demo delete deployment java-demo
# Nach einem abgeschlossenen Scan
scripts/verify-installation.sh --version 1.0.1-fixture --inactive > .local/java-inactive.json
```

Die Java-Anwendung öffnet keine Netzwerkports. Das Fixture enthält eine ältere Log4j-Version zur Inventarisierung. Die Anwendung lädt diese Bibliothek nicht. Das Manifest enthält eine Deny-all-NetworkPolicy, deren Durchsetzung ein NetworkPolicy-fähiges CNI voraussetzt. Beide Versionen können im PoC über dieselbe Registry unter unterschiedlichen, unveränderlich verwendeten Tags veröffentlicht werden.

`verify-installation.sh` liefert JSON und Exit-Code 1, wenn ein Abnahmekriterium verfehlt wird. Der Schwellenwert beträgt 95 %. Die Vergleichsliste enthält ausschließlich Container mit laufendem Status, einschließlich aktuell laufender Init- oder Ephemeral-Container. Ressourcen stammen aus der Kubelet Summary API. Dafür benötigt der ausführende Benutzer Zugriff auf `nodes/proxy`.

Der Report enthält den Image-ID-Rohwert der Runtime für jedes Image ohne passendes Projekt. `runtime_id_is_bare_digest` markiert Image-IDs ohne Registry-Referenz. Den Wert mit dem Operator-Log und der dort verwendeten Pull-Referenz abgleichen. Ein Bare Digest allein belegt keinen Registry-Fehler. Laufende Container, deren Image-ID fehlt, stehen unter `running_containers_without_image_id` und verhindern eine erfolgreiche Coverage-Abnahme.

Der Standardscan beginnt zur vollen Stunde in der Zeitzone des Operator-Containers (UTC im PoC). Als zeitlich verkürzten Abnahmelauf kann man Terraform zusätzlich `-var='scan_schedule=* * * * *'` mitgeben. Anschließend ohne diesen Override erneut anwenden.

## Rückbau

```bash
ROOT=provisioning/dependency-track
kubectl --context "$KUBE_CONTEXT" get nodes
terraform -chdir="$ROOT" output cluster_id
kubectl --context "$KUBE_CONTEXT" delete namespace demo --ignore-not-found
terraform -chdir="$ROOT" destroy -var-file="$PWD/.local/kind.tfvars"
kubectl --context "$KUBE_CONTEXT" get ns,pv,crd
kind delete cluster --name dtrack-poc --kubeconfig "$KUBECONFIG"
docker rm -f dtrack-poc-registry
```

`terraform destroy` entfernt die verwalteten Namespaces inklusive der dortigen PersistentVolumeClaims und Secrets. Helm behält die CRDs von CloudNativePG und Traefik. Beim Löschen des entbehrlichen kind-Clusters verschwinden auch diese CRDs. Vor einem Neuaufbau ein separates lokales Verzeichnis für State, Kubeconfig und Zugangsdaten verwenden.

## Module und Portabilität

| Verzeichnis | Schnittstelle und Aufgabe |
| --- | --- |
| `terraform/cnpg-operator` | `namespace`. Installiert den offiziellen Operator samt CRDs. |
| `terraform/cnpg-cluster` | Namespace, Clustername, Datenbank, Benutzer, Image, Instanzzahl, StorageClass und Speichergröße. Liefert RW-Service-FQDN, Datenbankname und Application-Secret-Name. |
| `terraform/secret-sync` | Quell- und Ziel-Namespace und Secret-Namen. Synchronisiert die beiden Zugangsdaten. |
| `terraform/dependency-track` | Namespace, Datenbank-Host und -Name, Secret, Storage, Ingress und Ressourcen. Liefert die interne API-URL. |
| `terraform/sbom-operator` | Namespace, API-URL, Secret, Cluster-ID, Fünf-Felder-Cron, Ressourcen und Registry-Einstellungen. |
| `provisioning/dependency-track` | Orchestriert Module, Namespaces und optional Traefik. |
| `kind/`, `demo/java/` | Lokale Umgebung, Registry-Anbindung und Java-Workload. |

Auf einem vorhandenen Cluster die Werte für Context, StorageClass, Cluster-Domain und Ingress anpassen. Mit `install_ingress_controller = false` wird vorhandener Ingress weiterverwendet. Das TLS-Secret kann dort durch die vorhandene PKI bereitgestellt werden. Alle Module erhalten ihre Namespaces vom aufrufenden Root-Modul. Die Module verwenden die konfigurierte Kubernetes-API unabhängig von der Clusterdistribution.

[Architektur](docs/architecture.md) · [Konfiguration](docs/configuration.md) · [Testergebnisse](docs/test-results.md) · [Go-/No-Go](docs/go-no-go.md)
