# Entscheidungsvorlage

**Go für die lokale Infrastruktur. No-Go für einen produktiven Rollout.**

Ein frischer Terraform-Apply, der driftfreie Plan, die Datenbank-Persistenz samt Rotation und der Rückbau im separaten Cluster sind belegt. Im Minutentest stieg die Inventarabdeckung von 46,67 % auf 100 %, nachdem die kind-Systemimages auflösbare Registry-Referenzen meldeten und der private Proxy passende Zugangsdaten erhielt. Der vollständige GitHub-Advisory-Abgleich setzt einen Token voraus. [Testbericht](test-results.md)

| Freigabekriterium | Erforderlicher Nachweis |
| --- | --- |
| Datenquellen | Erfolgreicher Vollabgleich aller vereinbarten Quellen, überwachte Aktualität, Rate-Limits und verwaltete Token. |
| Inventarabdeckung | Mindestens 95 % im Zielcluster über mehrere Zyklen, einschließlich Multiarch, privater Repositories, Mirror-Fällen und Workload-Updates. Abweichungen je Image zuordnen. |
| Team-Verantwortung | Verbindliches Labelschema, Behandlung geteilter Images und Routing bei fehlenden Labels. |
| Betriebsfähigkeit | CPU, Arbeitsspeicher, PVC, Registry-Rate und Dauer von Voll- und Folgescans über einen repräsentativen Zeitraum messen. |
| Verfügbarkeit und Recovery | PostgreSQL-Hochverfügbarkeit, Backup/PITR, Rücksicherung und Umgang mit dem Dependency-Track-PVC samt Schlüssel testen. |
| Sicherheit | SSO, TLS mit verwalteter PKI für Ingress und Datenbank, Secret-Verschlüsselung, Zugriffstrennung, NetworkPolicies, Audit und Rotation umsetzen. |
| Least Privilege | Clusterweite K8s-Secret-Leserechte des Operators und Portfolio-Schreibrechte in v4 bewerten. Schutz gegen missbräuchliche Images und Größenlimits vorsehen. |
| Lieferkette | Release-Pins und Digests regelmäßig aktualisieren, Herkunft prüfen, Upgrades mit Testdaten ausführen und Rückfall planen. |
| Monitoring | Scheduler-Läufe, Laufzeit, Registry- und Uploadfehler sowie ausstehende SBOM-Verarbeitung erfassen. Für verfehlte Abdeckung und überalterte Schwachstellenfeeds alarmieren. |

Der SBOM Operator hat in 0.50.2 einen versionierten CycloneDX-Encoder, ein offizielles Helm-Chart im Maintainer-Repository und Tests für Reaktivierung sowie Multi-Cluster-Status. Der Scan, das K8s-Inventar, das Syft-Cataloging und die REST-Zielintegration hängen an unterschiedlichen Bibliotheken. Das erfordert Release-Tests insbesondere bei Updates von Kubernetes, Syft und Dependency-Track. Der im PoC relevante Sekunden-Offset sowie Projektidentitäten müssen als Upgrade-Checks erhalten bleiben. Der PoC nutzt kurze Polling-Logik zur Secret-Projektion. Vor einer produktiven Nutzung sind eine betriebene Standardlösung mit Feldprojektion oder eine klar zugeordnete Wartungsverantwortung sinnvoll.

Ein unveränderter Digest kann mehrere Tag- oder Repository-Referenzen zusammenführen. Der Test mit identischem Inhalt in zwei Registries teilte ein Projekt. Der getrennte Registry-Test nutzte einen eigenen Digest. Für die produktive Zuordnung muss festgelegt werden, ob die Ziele Image-Inhalt, Repository-Herkunft oder ausgerollte Versionen abbilden sollen.

[Release und Quellcode 0.50.2](https://github.com/ckotzbauer/sbom-operator/tree/0.50.2) · [Lifecycle-Tests](https://github.com/ckotzbauer/sbom-operator/blob/0.50.2/internal/target/dtrack/dtrack_target_test.go)
