# Betrieb

## Konfiguration ändern

| Was | Wie und warum |
| --- | --- |
| Cluster-Basis | `provisioning/cluster` verwaltet Traefik, CNPG-Operator und Replicator. Bei vorhandenem Ingress oder Replicator die jeweilige Variable `install_ingress_controller` oder `install_kubernetes_replicator` auf `false` setzen. |
| Anwendung | `provisioning/dependency-track/infrastructure` verwaltet PostgreSQL, Secret-Freigabe, Dependency-Track und Bootstrap. Der Replicator kopiert `dtrack-db-app` in den Namespace `dependency-track`. Nach einer DB-Passwortrotation das API-Deployment neu starten, damit der Verbindungspool das aktualisierte Passwort einliest. |
| Benutzer, Teams und Operator | `provisioning/dependency-track/configuration` über `terraform.tfvars` oder `TF_VAR_*` konfigurieren. Der Root ruft `terraform/dependency-track/modules/config` erst nach dem Bootstrap auf, da der Provider auf die API zugreift. |
| Ingress-Klasse | `TF_VAR_ingress_class` für beide Roots setzen, damit Controller und Anwendung dieselbe Klasse nutzen. |
| GitHub Advisories | `GITHUB_TOKEN_FILE` auf eine Datei mit Modus 0600 und Token ohne Zeilenumbruch setzen. `make dependency-track-install` aktualisiert das Secret und löst den nötigen API-Rollout aus. NVD und OSV werden automatisch aktiviert. |
| Private Registry | Pod-Pull-Secret verwenden oder `fallback_pull_secret` im Operator-Namespace setzen. Bei einem Proxy dessen Adresse im Pull-Secret hinterlegen. |

## Vorhandenen lokalen State aufteilen

1. Laufende Terraform-Aufrufe beenden. Die Befehle in Bash aus dem Repository ausführen, wenn die Cluster-Komponenten noch in `infrastructure.tfstate` liegen und `cluster.tfstate` noch fehlt.
2. Den Infrastruktur-State sichern und die Cluster-Ressourcen in ihren eigenen State verschieben.

```bash
umask 077
state_dir=$(realpath "${POC_LOCAL_DIR:-.local}")
cp -p "$state_dir/infrastructure.tfstate" "$state_dir/infrastructure.before-cluster-split.tfstate"
terraform -chdir=provisioning/cluster init -reconfigure

addresses=(
  'kubernetes_namespace_v1.stack["cnpg-system"]'
  'kubernetes_namespace_v1.stack["ingress-system"]'
  'module.cnpg_operator'
  'helm_release.ingress[0]'
  'helm_release.kubernetes_replicator[0]'
)
for address in "${addresses[@]}"; do
  resources=$(terraform -chdir=provisioning/cluster state list \
    -state="$state_dir/infrastructure.tfstate" "$address") || break
  if [[ -n $resources ]]; then
    terraform -chdir=provisioning/cluster state mv \
      -state="$state_dir/infrastructure.tfstate" \
      -state-out="$state_dir/cluster.tfstate" "$address" "$address" || break
  fi
done
```

3. `make cluster-plan` prüfen. Der Replicator wird beim Wechsel nach `replicator-system` ersetzt. Die Secret-Replikation kann dabei kurz pausieren.
4. `make install` ausführen. Bei einer Altinstallation mit Secret-Sync wechselt Dependency-Track von `dtrack-database` auf `dtrack-db-app`.
5. Für v4-Daten den [offiziellen Migrationspfad](https://dependencytrack.github.io/docs/next/guides/administration/migrating-from-v4/) verwenden.

## Fehler prüfen

| Symptom | Vorgehen |
| --- | --- |
| Admin-Login scheitert nach DB-Neuerstellung | `make dependency-track-install` ausführen. Der Wrapper prüft den Login und ersetzt bei Bedarf den abgeschlossenen Bootstrap-Job. Logs mit `kubectl -n dependency-track logs job/dependency-track-bootstrap` prüfen. |
| Image erscheint nicht | Pod-Image-ID, Pull-Secrets und Registry-Proxy mit den sbom-operator-Logs abgleichen. |
| Findings fehlen | Spiegelstatus der Quellen und BOM-Verarbeitung prüfen. Der erste Quellenabgleich kann länger dauern. |
| WIF schlägt fehl | [Token Exchange testen](workload-identity-federation.md#token-exchange-testen). |

## Produktion absichern

- TLS auch für interne Bootstrap- und Operator-Aufrufe konfigurieren. Dafür `bootstrap_api_url` und `dependency_track_url_internal` verwenden.
- State verschlüsseln und Zugriff begrenzen. Der Provider kann Initialpasswörter menschlicher Benutzer im State ablegen.
- Den Zugang zu DB- und Registry-Secrets über RBAC begrenzen. Der Replicator hat clusterweite Secret-Rechte. Nur vertrauenswürdige Provisionierungsidentitäten sollen Secrets im Push-Quellnamespace `dependency-track-db` anlegen oder annotieren dürfen.
