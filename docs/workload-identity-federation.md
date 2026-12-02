# Workload Identity Federation

```mermaid
sequenceDiagram
    participant TF as Terraform
    participant API as Kubernetes API
    participant K as kubelet
    participant OP as sbom-operator
    participant DT as Dependency-Track
    TF->>API: OpenID-Discovery und öffentliche JWKS lesen
    TF->>DT: OIDC-Provider, Service Account und exaktes Subject-Binding anlegen
    TF->>API: Operator-Service-Account und Pod mit Token-Projektion anlegen
    K->>API: TokenRequest für Service Account und Audience
    API-->>K: Signiertes Kubernetes JWT
    K-->>OP: Token-Datei schreibgeschützt projizieren
    OP->>DT: RFC 8693 Token Exchange mit JWT, Provider und Service Account
    DT->>DT: Signatur, Issuer, Audience, Ablauf, Subject und Kontostatus prüfen
    DT-->>OP: Access Token mit expires_in
    OP->>DT: Bearer-Session für Projektliste, SBOM-Upload und Projektpflege
    loop Lebenszyklus
        K->>API: Projiziertes JWT erneuern
        API-->>K: Neues JWT
        K-->>OP: Token-Datei aktualisieren
        OP->>OP: Vor Session-Ablauf oder beim nächsten Aufruf nach HTTP 401 Datei erneut lesen
        OP->>DT: Erneuter Token Exchange
        DT-->>OP: Neue Session
    end
```

| Aufgabe | Vorgehen |
| --- | --- |
| Identität zuordnen | Den exakten Kubernetes-Subject `system:serviceaccount:sbom-operator:sbom-operator` an `svc:sbom-operator` binden. Die Standard-Audience lautet `dependency-track-kind`. |
| JWKS nach Clusterwechsel aktualisieren | `make dependency-track-install` ausführen. Der Wrapper liest Issuer und öffentliche JWKS erneut aus Kubernetes. Damit kann Dependency-Track Tokens des neuen Signaturschlüssels prüfen. |
| Zugriff widerrufen | Binding entfernen, um neue Exchanges zu blockieren. Für sofortigen Entzug bestehender Sessions den Service Account suspendieren. |

## Token Exchange testen

In Bash ausführen. Die temporären Dateien enthalten Zugangsdaten und werden beim Verlassen der Shell entfernt.

```bash
umask 077
probe=$(mktemp -d)
trap 'rm -rf -- "$probe"' EXIT
ca="${POC_LOCAL_DIR:-.local}/tls.crt"
url="${DTRACK_URL:-https://localhost:8443}"

kubectl --context "${KUBE_CONTEXT:-kind-dtrack-poc}" -n sbom-operator \
  create token sbom-operator --audience dependency-track-kind --duration=10m |
  tr -d '\n' > "$probe/subject.jwt"

curl --fail --silent --show-error --cacert "$ca" \
  --data-urlencode 'grant_type=urn:ietf:params:oauth:grant-type:token-exchange' \
  --data-urlencode 'subject_token_type=urn:ietf:params:oauth:token-type:jwt' \
  --data-urlencode "subject_token@$probe/subject.jwt" \
  --data-urlencode 'workload_identity_provider=kind-dev' \
  --data-urlencode 'service_account=sbom-operator' \
  "$url/api/v2/oauth/token" > "$probe/response.json"

jq -er '"Authorization: Bearer " + .access_token' "$probe/response.json" > "$probe/header"
curl --fail --silent --show-error --cacert "$ca" --header "@$probe/header" \
  "$url/api/v1/user/self" | jq -r '.username'
```

Erwartete Ausgabe: `svc:sbom-operator`.

| Fehler | Prüfen |
| --- | --- |
| HTTP 400 beim Exchange | Issuer, Audience, JWKS, Ablauf, Binding und Konto. |
| HTTP 401 an der Projekt-API | Session-Ablauf oder suspendiertes Konto. |
| HTTP 403 an der Projekt-API | Berechtigungen und Zugriff auf das Parent-Projekt. |
