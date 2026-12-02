# Capture response bodies and status codes without writing credentials to logs.
dtrack_request() {
    dtrack_path=$1
    dtrack_stdin=$2
    shift 2
    dtrack_response=$(
        printf '%s' "$dtrack_stdin" |
            curl --disable --silent --max-time 10 --proto '=http,https' \
                --write-out '\n%{http_code}' "$@" "${DTRACK_URL%/}$dtrack_path"
    ) || dtrack_response='
000'
    unset dtrack_stdin
    dtrack_status=${dtrack_response##*"
"}
    dtrack_body=${dtrack_response%"
"*}
    unset dtrack_response
}

dtrack_submit() {
    dtrack_request "$1" "$2" \
        --header 'Content-Type: application/x-www-form-urlencoded' --data-binary @-
}

dtrack_login() {
    dtrack_form=$(DTRACK_FORM_PASSWORD="$1" jq -nr \
        '"username=admin&password=" + (env.DTRACK_FORM_PASSWORD | @uri)') || return 1
    dtrack_submit /api/v1/user/login "$dtrack_form"
    unset dtrack_form
    if [ "$dtrack_status" = 200 ]; then
        dtrack_body=$(printf '%s' "$dtrack_body")
        case "$dtrack_body" in
            ''|*[[:space:]]*) return 1 ;;
        esac
    fi
}

dtrack_authenticated_get() {
    dtrack_request "$1" "Authorization: Bearer $dtrack_token
" --header @-
}
