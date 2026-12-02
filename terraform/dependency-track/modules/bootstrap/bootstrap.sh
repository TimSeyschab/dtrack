#!/bin/sh
set +x
set -eu

# The Job embeds api.sh before this script. Local callers read it from disk.
if ! command -v dtrack_login >/dev/null 2>&1; then
    . "$(dirname "$0")/api.sh"
fi

: "${DTRACK_URL:?Missing Dependency-Track URL}"
: "${DTRACK_ADMIN_PASSWORD:?Missing desired admin password}"
if [ -n "${DTRACK_CA_FILE:-}" ]; then
    export CURL_CA_BUNDLE="$DTRACK_CA_FILE"
fi
password=$(printf '%s' "$DTRACK_ADMIN_PASSWORD")
initial=$(printf '%s' "${DTRACK_INITIAL_PASSWORD:-}")
check_only=false
wait_seconds=600
case "${1:-}" in
    --check) check_only=true; wait_seconds=90 ;;
    '') ;;
    *) exit 2 ;;
esac
deadline=$(( $(date +%s) + wait_seconds ))

attempt() {
    dtrack_request /api/version ""
    [ "$dtrack_status" = 200 ] || return 1
    if ! printf '%s' "$dtrack_body" | jq -e '.version | startswith("5.2.")' >/dev/null 2>&1; then
        echo 'Dependency-Track 5.2.x required.' >&2
        return 2
    fi

    dtrack_login "$password" || return 2
    case "$dtrack_status" in
        200) return 0 ;;
        401|403) ;;
        *) return 1 ;;
    esac
    if "$check_only"; then
        return 3
    fi
    if [ -z "$initial" ] || [ "$initial" = "$password" ]; then
        echo 'Distinct initial and desired passwords required.' >&2
        return 2
    fi
    form=$(DTRACK_FORM_INITIAL="$initial" DTRACK_FORM_PASSWORD="$password" jq -nr '
        "username=admin&password=" + (env.DTRACK_FORM_INITIAL | @uri)
        + "&newPassword=" + (env.DTRACK_FORM_PASSWORD | @uri)
        + "&confirmPassword=" + (env.DTRACK_FORM_PASSWORD | @uri)
    ') || return 2
    dtrack_submit /api/v1/user/forceChangePassword "$form"
    unset form
    case "$dtrack_status" in
        200|401|403)
            # Concurrent attempts may already have changed the password.
            dtrack_login "$password" || return 2
            [ "$dtrack_status" = 200 ] ;;
        *) return 1 ;;
    esac
}

while :; do
    result=0
    attempt || result=$?
    case "$result" in
        0|3) exit "$result" ;;
        2) echo 'Invalid bootstrap input or API response.' >&2; exit 1 ;;
    esac
    case "$dtrack_status" in
        000|408|429|502|503|504) ;;
        *) printf 'Bootstrap API request failed (HTTP %s).\n' "$dtrack_status" >&2; exit 1 ;;
    esac
    if [ "$(date +%s)" -ge "$deadline" ]; then
        echo 'Timed out waiting for the Dependency-Track API.' >&2
        exit 1
    fi
    sleep 5
done
