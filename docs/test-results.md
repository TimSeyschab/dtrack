# Abnahme auf kind

Getestet mit Kubernetes 1.35, Dependency-Track 5.2.2, Terraform 1.17.2, Dependency-Track-Provider 0.7.0, Replicator 2.12.6 und sbom-operator 0.50.2.

| Prüfung | Ergebnis |
| --- | --- |
| Terraform | Drei driftfreie Pläne. Cluster-Basis separat installiert. Nach `make destroy` liefen die Cluster-Komponenten weiter. Separater Cluster-Rückbau erfolgreich. State-Aufteilung an einer Kopie getestet. |
| Bootstrap und Secrets | Passwortwechsel und Wiederherstellung nach DB-Neuerstellung erfolgreich. Das CNPG-Secret wurde beim Rotationstest nur in den freigegebenen Namespace gespiegelt. |
| WIF | Upload nach Session-Ablauf und Token-Rotation erfolgreich. Falsche Identität, Audience und Signatur abgelehnt. Wechsel der JWKS, Binding-Entzug und Kontosuspendierung geprüft. |
| Java-Demo | SBOM, Maven- und Runtime-Komponenten, Tags, private Registry und Versionswechsel bestätigt. Die alte Version wurde deaktiviert. Die kritische Policy meldete einen Verstoß. |
| Quellen und Grenzen | NVD- und OSV-Abgleich abgeschlossen. GitHub blieb ohne Zugangsdaten ungetestet. Die exakte CVE-Zuordnung am Fixture blieb offen. Der bestehende Secret-Sync-Rollout wurde nicht live migriert. |
