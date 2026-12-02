#!/usr/bin/env bash
set +x
set -euo pipefail

. "$(dirname "$0")/../terraform/dependency-track/modules/bootstrap/api.sh"
if [[ -n ${DTRACK_CA_FILE:-} ]]; then
    export CURL_CA_BUNDLE="$DTRACK_CA_FILE"
fi

fail() {
    printf 'Could not read Dependency-Track configuration (HTTP %s).\n' "${dtrack_status:-000}" >&2
    exit 1
}

dtrack_login "$DTRACK_ADMIN_PASSWORD" || fail
[[ $dtrack_status == 200 ]] || fail
dtrack_token=$dtrack_body

if [[ ${1:-} == --missing-resources ]]; then
    # Provider 0.7.0 surfaces these API 404 responses as refresh errors.
    jq -c 'group_by([.kind, .id])[]' |
        while IFS= read -r resources; do
            kind=$(jq -er '.[0].kind' <<< "$resources")
            id=$(jq -er '.[0].id | @uri' <<< "$resources")
            dtrack_authenticated_get "/api/v1/$kind/$id"
            case "$dtrack_status" in
                200) ;;
                404)
                    [[ $dtrack_body == "The $kind could not be found." ]] || fail
                    jq -r '.[].address' <<< "$resources"
                    ;;
                *) fail ;;
            esac
        done
    exit 0
fi

for name in nvd github osv; do
    dtrack_authenticated_get "/api/v2/extension-points/vuln-data-source/extensions/$name/config"
    [[ $dtrack_status == 200 ]] || fail
    jq -ce --arg name "$name" '
        .config
        | if type != "object" then error("Invalid extension configuration") else . end
        | if $name == "github" then
            if (env.GITHUB_TOKEN_FILE // "") != "" then
                if any(.appId, .installationId, .appPrivateKey; (. // "") != "")
                then error("Existing GitHub App settings conflict with GITHUB_TOKEN_FILE.")
                else .apiToken = "GITHUB_TOKEN"
                end
            else .
            end
            | if (.apiToken // "") != "" or all(.appId, .installationId, .appPrivateKey; (. // "") != "")
              then .enabled = true
              else ("GitHub Advisories requires a token or GitHub App credentials.\n" | stderr | empty), .
              end
          else .enabled = true
          end
        | if $name == "osv" and ((.ecosystems // []) | length == 0) then .ecosystems = ["Maven"] else . end
        | {($name): (tojson)}
    ' <<< "$dtrack_body"
done | jq -se 'add'
