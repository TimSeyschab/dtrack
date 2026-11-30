# Testergebnisse

## Übergabe vom Ursprungsrechner

Der Lauf verwendete ein reduziertes API-Profil. Der Terraform-Apply auf kind, ein gebundenes CNPG-PVC, der API-Healthcheck über geprüftes HTTPS und der Anwendungsbootstrap waren erfolgreich. Der automatische Import von Java `1.0.0` belegte CycloneDX 1.6, Corretto als RPM, Commons Lang als Maven-Abhängigkeit, `team=demo-team` und `kubernetes-cluster=dtrack-poc`.

OSV Maven meldete einen abgeschlossenen Abgleich. NVD war im Vollabgleich, GitHub Advisories wartete auf einen Token. Für das bereitgestellte Fixture blieben CVE-, Policy- und Deaktivierungsnachweis offen. Die während des Scans erhobene Bestandsmessung belegt das Coverage-Ziel nicht. Datum, Ressourcenwerte und Scan-Dauer sind in der Übergabe nicht enthalten.

## 30. November 2026, Neuaufbau auf kind

Terraform 1.17.2, Helm-Provider 2.17.0, Kubernetes-Provider 2.38.0 und kind 0.31.0 mit Kubernetes 1.35.0. Standardprofil mit 2 CPU und 8 GiB API-Request sowie 4 CPU und 8 GiB API-Limit. `terraform init -lockfile=readonly`, `validate` und ein regulärer Apply liefen erfolgreich. Der Apply legte elf Terraform-Ressourcen an.

| Prüfung | Ergebnis |
| --- | --- |
| CNPG | Operator 1/1 bereit, Cluster-CRD etabliert, PVC mit 10 GiB gebunden. Die erste Chart-Installation endete vor dem initialisierten PostgreSQL. Das lokale Chart 0.2.0 ergänzt einen Helm-Hook, der auf den RW-Service wartet. Der Upgrade-Hook auf dem Hauptcluster lief erfolgreich. |
| Dependency-Track und TLS | API und Frontend über den Ingress erreicht. Der API-Healthcheck meldete beide externen Datenbank-Verbindungspools als `UP`. |
| Bootstrap | Zweimal erfolgreich ausgeführt. Beide Läufe bestätigten die Rechte `BOM_UPLOAD`, `PORTFOLIO_MANAGEMENT` und `VIEW_PORTFOLIO`. |
| Drift | Plan im Standardprofil nach Chart-Upgrade mit Exit-Code 0 und `No changes`. |
| Frische Installation mit Chart 0.2.0 | Der separate Cluster installierte CNPG-Operator, PostgreSQL, Secret-Sync, Dependency-Track und SBOM Operator ohne `-target`. PostgreSQL und dessen RW-Service waren bei Abschluss des Hooks bereit. Der Secret-Sync startete danach. Der Plan hatte Exit-Code 0. |
| Datenbank-Persistenz | Eine Testzeile war nach dem Neustart des Primärpods über den RW-Service lesbar. Pod-UID änderte sich, PV-Zuordnung blieb gleich. Für den regulären Shutdown wurde die API vorübergehend auf null Replikate skaliert, um die Verbindungspools zu schließen. |
| DB-Rotation | Der RW-Service akzeptierte die neuen Zugangsdaten und wies die alten zurück. Die Zielprojektion enthielt exakt `username` und `password`. Nach Neustart war die API wieder bereit. Der Vergleich erfolgte im Speicher. |
| Rückbau | `terraform destroy` entfernte elf Ressourcen im separaten Cluster `dtrack-destroy`. Anschließend blieben nur die fünf kind-Namespaces und 36 Helm-CRDs (11 CNPG, 25 Traefik). Kein PV verblieb. Der kind-Testcluster wurde danach gelöscht. |
| Schwachstellenquellen | OSV Maven meldete am 30. November um 21:41:52 UTC einen abgeschlossenen Vollabgleich. NVD begann den Vollabgleich über die API ohne Key. Der zwischenzeitliche Test der Jahresfeeds endete ohne bestätigten Vollabgleich. GitHub Advisories war aktiviert und wartet auf einen Token. |

### Inventar und Registry

Die folgenden Ergebnisse stammen aus dem **Minutentest** mit `scan_schedule=* * * * *`. Der Operator gab CycloneDX 1.6 als aufgelöstes Format aus und griff über den internen Service auf Dependency-Track zu.

| UTC | Abdeckung | Images ohne Team | Abweichungen |
| --- | ---: | ---: | --- |
| 21:42 | 7/15 (46,67 %) | 15/15 (100 %) | CoreDNS, etcd, kindnet, kube-apiserver, kube-controller-manager, kube-proxy, kube-scheduler und local-path-provisioner meldeten nackte Config-Digests. Der Operator versuchte diese als Docker-Hub-Referenz `library/sha256` zu laden. |
| 21:47 | 16/17 (94,12 %) | 15/17 (88,24 %) | Nach Vorbereitung der Systemimages wurden alle acht Systemimages inventarisiert. Der private Registry-Proxy wies den Pull des Operators mit HTTP 401 zurück. Der Workload war mit seinem Pod-Pull-Secret bereit. |
| 21:50 | 19/19 (100 %) | 15/19 (78,95 %) | Alle laufenden Images passten anhand des Runtime-Digests und des Cluster-Tags zu aktiven Projekten. Der private Registry-Pull lief mit dem Fallback-Secret für den Proxy-Host. |
| 21:51 | 15/15 (100 %) | 15/15 (100 %) | Nach Entfernen aller Test-Workloads war die Infrastruktur weiterhin vollständig abgedeckt. |

Der Minutenscan um 21:46 UTC erreichte nach 32 Sekunden seinen letzten protokollierten Upload- beziehungsweise Lifecycle-Vorgang. Der Folgescan mit zwei neuen Images um 21:50 UTC meldete den letzten Upload nach sechs Sekunden. Die Coverage-Snapshotmessung war nach 27 Sekunden vollständig. Das sind Zeitpunkte aus Operator-Log und API-Snapshot.

Nach dem Minutentest wurde der stündliche Standard `0 0 * * * *` im Operator-Deployment verifiziert. Nach dem Rückbau der Admission-Testkonfiguration startete der CNPG-Operator wegen einer verlorenen Kubernetes-Lease neu. Der anschließende Readiness-Check war erfolgreich. Um 21:53 UTC waren 15/15 Infrastruktur-Images abgedeckt. API und Frontend waren über geprüftes HTTPS erreichbar, der Abschlussplan war driftfrei. Ein Lauf zur vollen Stunde bleibt als eigener Nachweis offen.

- **Transparenter Mirror:** Die Java-Referenz blieb im Pod `localhost:5500/java-demo:1.0.0`. Containerd und Operator griffen über die lokale Registry zu. Der Operator legte die Projektversion `1.0.0` an.
- **Private Registry:** Ein anonymer Zugriff ergab HTTP 401. Ein Pod-Pull-Secret ermöglichte den Workload-Pull. Nach Hinterlegen der Proxy-Adresse im Fallback-Secret importierte der Operator das private Image. Ein erster Versuch mit demselben Inhalt wie das öffentliche Image teilte ein Projekt über den Digest. Für den Authentifizierungstest wurde daher ein separater Digest erzeugt.
- **Admission-Rewrite:** Eine an den Testnamespace gebundene MutatingAdmissionPolicy schrieb `example.invalid/java:1.0.0` bei Pod-Erstellung auf die direkt erreichbare Registry-Adresse um. Containerd und der Scanner nutzten diese Adresse. Der Operator legte das Projekt unter der umgeschriebenen Referenz an.
- **Versionen und Folgescans:** Java `1.0.0` und `1.0.1-fixture` erschienen als getrennte Versionen. Beim Wechsel deaktivierte der Operator `1.0.0` und behielt das Projekt. Das zusätzliche Digest-only-Image hatte den vollständigen `sha256:`-Digest als Version. Der Scan um 21:50 UTC lud die zwei neuen Images hoch. Für die bereits bekannten Digests erschien kein erneuter Upload.
- **Fixture:** Corretto-RPM, Commons Lang, Log4j und Team- sowie Cluster-Tag waren im Projekt sichtbar. Die API lieferte eine Verletzung der Policy `Severity = CRITICAL` und die kritischen Advisories `GHSA-7rjr-3q55-vv33` und `GHSA-jfh8-c2jp-5v3q`. Ein expliziter CVE-Nachweis blieb im Lauf offen.
- **Entfernen der Workloads:** Der Minutenscan um 21:51 UTC deaktivierte die vier Testprojekte. Die API lieferte das Fixture weiterhin mit `active=false` und ohne Cluster-Tag.

### Ressourcenmessung

Kubelet Summary API um 21:50:27 UTC. CPU in Millicores und RAM als Working Set in MiB. Der Zeitpunkt liegt während des NVD-Feed-Imports. Die Stichprobe zeigt die momentane Nutzung im 8-GiB-API-Profil.

| Komponente | CPU (m) | RAM (MiB) |
| --- | ---: | ---: |
| Dependency-Track API | 1405,16 | 1080,49 |
| Dependency-Track Frontend | 0,02 | 23,34 |
| CNPG-Operator | 2,11 | 24,61 |
| PostgreSQL | 1234,98 | 438,54 |
| Secret-Sync | 8,29 | 14,39 |
| Traefik | 0,10 | 25,80 |
| SBOM Operator | 0,03 | 147,96 |
| CoreDNS, zwei Container | 1,25 / 1,38 | 15,04 / 15,13 |
| etcd | 10,18 | 80,75 |
| kindnet | 0,10 | 12,55 |
| Kubernetes API | 34,64 | 317,09 |
| Controller Manager | 4,64 | 73,05 |
| kube-proxy | 0,22 | 15,18 |
| Scheduler | 4,29 | 23,77 |
| Local Path Provisioner | 0,05 | 8,71 |
| Java-Fixture | 0,39 | 22,97 |
| Digest-Test | 0,33 | 22,79 |
| Private-Registry-Test | 0,33 | 23,00 |
| Admission-Test | 0,40 | 22,98 |
