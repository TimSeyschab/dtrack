# Architektur

```mermaid
flowchart LR
  Browser -->|HTTPS| Traefik
  Traefik --> Frontend
  Traefik --> API[Dependency-Track API]
  API -->|JDBC TLS| PG[CNPG PostgreSQL RW-Service]
  CNPG[CNPG Operator] --> PG
  CNPG -->|erzeugt| Source[Application-Secret im DB-Namespace]
  Source --> Sync[Secret-Sync]
  Sync --> Target[DB-Secret im Anwendungs-Namespace]
  Target -->|secretKeyRef| API
  Scanner[SBOM Operator] -->|liest Pod-Inventar| K8s[Kubernetes API]
  Scanner -->|liest Images| Registry[Container-Registries]
  Scanner -->|CycloneDX 1.6| API
```

Der CNPG-Operator installiert die CRDs. Helm wartet auf den Operator, bevor das lokale Cluster-Chart die `Cluster`-Ressource anlegt. Die CRD braucht während `terraform plan` noch nicht zu existieren. Kubernetes und CNPG übernehmen die dynamische Provisionierung von PVC, Primary und Read-Write-Service. Die Secret-Synchronisation wartet auf die CNPG-Zugangsdaten. Der API-Server wartet durch Startup-Probe und Helm auf seine Datenbankverbindung.

Das lokale Registry-Skript verbindet den Registry-Container mit dem kind-Docker-Netz. Containerd kennt den Hostnamen `localhost:5500` über `hosts.toml`, während der Scanner dieselbe Registry über ihre Docker-Bridge-Adresse erreicht. Die Zuordnung wird als Terraform-Variable übergeben. Erneut ausführen, wenn die Registry mit einer anderen Adresse neu angelegt wurde. Die Registry und kind selbst gehören zum lokalen Host-Bootstrap. Die Kubernetes-Stack-Ressourcen liegen in Terraform.

Dependency-Track nutzt ein eigenes PVC für lokale Indizes, Mirror-Artefakte und den Schlüssel für verschlüsselte Einstellungen. Die Anwendungsdaten liegen in der externen PostgreSQL-Datenbank. `sslmode=require` erzwingt Verschlüsselung der JDBC-Verbindung. Eine PKI mit `verify-full` und kontrollierter CA-Verteilung gehört zu den Produktionsmaßnahmen.

## Festgelegte Versionen

| Baustein | Pin |
| --- | --- |
| kind Node | Kubernetes 1.35.0 mit Manifest-Digest |
| Terraform / Helm-Provider / Kubernetes-Provider | >= 1.12.0 und < 2.0.0 / 2.17.0 / 2.38.0 plus Provider-Lockdatei |
| CNPG | Helm-Chart 0.29.2 / Operator 1.30.2 |
| PostgreSQL | CNPG PostgreSQL 17.11, Build 202608170816 mit Manifest-Digest |
| Dependency-Track | Helm-Chart 1.8.0 / API und Frontend 4.14.7 mit Manifest-Digests |
| SBOM Operator | Helm-Chart 0.51.2 / Image 0.50.2 mit Manifest-Digest |
| Ingress | Traefik-Chart 43.0.0 / Image v3.8.0 |
| Secret-Sync | Lokales Chart 0.1.0 / Python-Basisimage mit Manifest-Digest |
| Registry / Java-Bases | Registry 3.0.0, Maven 3.9.11, Amazon Linux 2023.8 plus Manifest-Digests |

[Offizielles CNPG-Chart](https://github.com/cloudnative-pg/charts) · [Offizielles Dependency-Track-Chart](https://github.com/DependencyTrack/helm-charts) · [SBOM Operator 0.50.2](https://github.com/ckotzbauer/sbom-operator/tree/0.50.2)
