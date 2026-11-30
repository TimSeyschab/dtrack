# Konfiguration und Betrieb

## Datenbankzugang und Rotation

CNPG erzeugt `dependency-track-db/dtrack-db-app`. Terraform installiert ein leeres Ziel-Secret und den Synchronisierer per Helm. Der Dienst liest anschließend im Cluster ausschließlich das benannte Quellobjekt und übernimmt alle zehn Sekunden nur `username` und `password` nach `dependency-track/dtrack-database`. Die namespaced Rollen erlauben `get` auf der Quelle sowie `get` und `patch` auf dem Ziel. Terraform liest keine Secret-Daten. CNPGs Superuser-Passwortzugang ist deaktiviert. Das Ziel-Secret darf nur vom Synchronisierer geschrieben werden. Bei fehlender Quelle bleibt der letzte Stand erhalten und der Sync-Pod wird unready. Bei versehentlich gelöschtem Ziel-Secret das leere Helm-Objekt wiederherstellen und auf den Sync warten.

Bei der Rotation das Application-Secret durch den zuständigen Secret-Administrator aktualisieren. CNPG übernimmt den neuen Schlüssel in die primäre Datenbank. Falls andere Clients abgeleitete Felder wie `uri`, `jdbc-uri` oder `pgpass` verwenden, müssen diese in derselben Änderung aktualisiert werden. Dependency-Track verwendet ausschließlich Benutzername und Passwort.

1. Rotation in einem Wartungsfenster durchführen und die Rückfallversion im Secret-Manager verfügbar halten.
2. Neues Passwort im Quell-Secret bereitstellen und die erfolgreiche Authentifizierung über den RW-Service mit dem neuen Passwort prüfen.
3. Übereinstimmung der beiden kopierten Felder im Speicher vergleichen, ohne Werte in Terminal oder Logs auszugeben.
4. `kubectl -n dependency-track rollout restart statefulset/dependency-track-api-server` ausführen und auf `rollout status` sowie `/health/ready` warten. Container lesen `secretKeyRef` beim Start. Der einzelne API-Pod hat während der Rotation eine Unterbrechung.

Für den separaten Persistenztest zunächst eine Testzeile in PostgreSQL schreiben und die PV-Zuordnung festhalten. Vor dem Löschen des CNPG-Primärpods die API im Testcluster auf null Replikate skalieren, damit die Verbindungspools den regulären PostgreSQL-Shutdown nicht verzögern. Nach dem Neustart Pod-UID, unveränderte PV-Zuordnung und Testzeile über den RW-Service prüfen. Danach die API wieder auf eine Replik skalieren und die Testtabelle löschen.

[CNPG-Bootstrap](https://cloudnative-pg.io/documentation/current/bootstrap/) · [Credential-Reconciliation in CNPG 1.30.2](https://github.com/cloudnative-pg/cloudnative-pg/blob/v1.30.2/internal/management/controller/instance_controller.go)

## Dependency-Track

Der Bootstrap setzt externe Schwachstellenquellen sowie die globale Policy `Severity = CRITICAL` mit `SEVERITY IS CRITICAL` und Status `FAIL`. Als OSV-Ecosystem dient standardmäßig Maven. Mehrere Ecosystems lassen sich mit `OSV_ECOSYSTEMS='Maven;PyPI'` konfigurieren.

Die initialen Mirrors laufen nach dem API-Neustart im Hintergrund. Prüfe `kubectl -n dependency-track logs statefulset/dependency-track-api-server` auf `Mirroring of … CVEs completed` (NVD), `Successfully mirrored … GHSAs` beziehungsweise `Mirror is already up-to-date` (GitHub) und `Google OSV mirroring complete` (OSV). Fortschrittsmeldungen sind Zwischenstände. Bei begrenzter NVD-Rate kann die Vollsynchronisation erheblich länger als der Infrastrukturaufbau dauern. Erfolgsereignisse und Zähler zentral aufbewahren. Nach dem Mirror kann eine bereits importierte Java-Version im Projekt über **Audit Vulnerabilities → Reanalyze** erneut analysiert werden.

Das Operator-Team `sbom-operator` erhält ausschließlich diese Dependency-Track-Rechte.

| Recht | Nutzung |
| --- | --- |
| `VIEW_PORTFOLIO` | Projekte, Tags und vorhandene Zuordnungen lesen. |
| `BOM_UPLOAD` | CycloneDX-BOMs übermitteln. |
| `PORTFOLIO_MANAGEMENT` | Fehlende Projekte beim Upload anlegen und Tags, Active- sowie Latest-Status ändern. Dieses Recht umfasst in v4 weitere Portfolio-Schreiboperationen. |

`PROJECT_CREATION_UPLOAD` wird durch das für Lifecycle-Änderungen erforderliche `PORTFOLIO_MANAGEMENT` bereits abgedeckt. Der Bootstrap legt Key und Parent-UUID in `sbom-operator/dtrack-sbom-api` ab. Der Parent gruppiert die Projekte des Clusters. Der Operator erhält die UUID über `SBOM_DTRACK_DEFAULT_PARENT_PROJECT`. Für eine Key-Rotation neuen Schlüssel für dasselbe Team erzeugen, Secret aktualisieren, Operator neu starten, einen erfolgreichen Scan prüfen und anschließend den alten Schlüssel in Dependency-Track widerrufen.

Für abweichende Root-Variablen die Terraform-Outputs `ingress_host`, `tls_secret_name`, `parent_project`, `api_key_secret_name` und `cluster_id` als `DTRACK_HOST`, `DTRACK_TLS_SECRET`, `DTRACK_PARENT_PROJECT`, `DTRACK_API_KEY_SECRET` und `DTRACK_CLUSTER_ID` an die Skripte übergeben. `DTRACK_URL`, `DTRACK_CA_FILE`, `KUBE_CONTEXT` und `POC_LOCAL_DIR` sind ebenfalls konfigurierbar.

## Registry und Operator

- Der Scheduler nutzt sechs Felder einschließlich Sekunden. Das Terraform-Modul nimmt fünf Felder entgegen und setzt Sekunden auf null. `0 * * * *` wird im Pod zu `0 0 * * * *`.
- Pod-Label `team` wird zu `team=<wert>`. Die Cluster-ID steht im Tag `kubernetes-cluster=<id>`. Ohne Team-Label erscheint das Projekt weiterhin in Dependency-Track. System-Workloads beeinflussen die Gesamtquote.
- Private Registries über Pod- oder ServiceAccount-ImagePullSecrets anbinden, soweit sie der Operator automatisch auflösen kann. Alternativ ein Registry-Read-only-Secret im Operator-Namespace anlegen und den Namen als `fallback_pull_secret` setzen. Bei externen Credential-Providern ist eine explizite Fallback- oder Registry-Identität erforderlich. Der Kubernetes-ClusterRole des Upstream-Charts erlaubt Secret-Lesezugriff für diese Funktion. Für Produktion Blast Radius und verfügbare Einschränkungen prüfen.
- Bei transparenten Containerd-Mirrors können Pod-Referenz und erreichbarer Registry-Host auseinanderfallen. `registry_proxies` akzeptiert Zuordnungen `quellhost=mirrorhost`. Der PoC benutzt sie für `localhost:5500`. Bei Admission-Rewrites auch die tatsächlich sichtbare Pod-Referenz, den Runtime-Digest und die Pull-Credentials prüfen. Erwartete Umschreibungen gegen den JSON-Bestandsvergleich prüfen. Uneindeutige Übereinstimmungen werden über die Rohreferenz nachvollzogen.
- Bei einem authentifizierten Mirror die Registry-Credentials auch für den vom Scanner kontaktierten Host bereitstellen. Im PoC authentifizierte sich der Kubelet mit dem Pull-Secret für die ursprüngliche Referenz. Der Scanner benötigte ein Fallback-Secret mit dem Proxy-Host als Schlüssel.
- Die lokale Bridge-Registry ist per HTTP erreichbar. Der Operator konnte den lokalen Proxy mit der Standardkonfiguration beziehen. `insecure_http_registry` bleibt standardmäßig deaktiviert und betrifft bei Aktivierung alle Registry-Verbindungen. Produktionsregistries über TLS bereitstellen.
- Tag-only-Referenzen bilden Projektversionen aus dem Tag. Wird ein Tag auf einen neuen Digest gesetzt, kann sich derselbe Projektdatensatz ändern. Bei expliziten Referenzen `name@sha256:…` wird der Digest zur Version, bei `name:tag@sha256:…` bilden Tag und Digest die Version. Für eindeutige historische Zuordnung die Digest-Form bevorzugen.
- Unveränderte bekannte Images können anhand des inventarisierten Digests übersprungen werden. Bereits inaktive Projekte mit identischem Digest können bei erneutem Deployment ohne weiteren Upload reaktiviert werden. Der aktive Status folgt der Nutzung im Cluster. In Tag-Modus entfernt der Operator beim letzten Verbraucher die Cluster-Zuordnung und deaktiviert erst ohne verbleibende Cluster-Zuordnung.
- Der Scan ist serialisiert. Ein langer Lauf kann den nächsten geplanten Start verdrängen. Beim ersten Scan Laufzeit, Registry-Fehler, BOM-Tokens und Vollständigkeit verfolgen.

[SBOM Operator 0.50.2, Konfiguration und Lifecycle](https://github.com/ckotzbauer/sbom-operator/blob/0.50.2/README.md)

## Auswertung im Portfolio

Auf der Projektliste kann ein Team-Tag direkt geöffnet beziehungsweise mit dem `tag`-Filter verwendet werden. Die Spalte **Vulnerabilities** zeigt die Verteilung je Schweregrad an. In Version 4.14.7 ist diese Spalte im Standard-Frontend nicht sortierbar. Der Validierungsreport gibt `portfolio_ranked_by_critical` mit absteigender CRITICAL-Zahl aus. `--team demo-team` filtert diese Rangliste, während der Coverage-Vergleich weiterhin den ganzen Cluster erfasst. Projekte ohne Kennzahlen stehen am Ende. **Policy Violations** zeigt betroffene Komponenten und die verletzte Bedingung.

[Portfolio-Implementierung in 4.14.7](https://github.com/DependencyTrack/frontend/blob/4.14.7/src/views/portfolio/projects/ProjectList.vue)
