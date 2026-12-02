#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."

action=${1:?Supply a provisioning action}
local_dir=$(realpath -m "${POC_LOCAL_DIR:-.local}")
mkdir -p -m 700 "$local_dir"
if [[ $(stat -c '%a' "$local_dir") != 700 ]]; then
  echo "The provisioning directory must have mode 0700." >&2
  exit 1
fi
exec 9>"$local_dir/provision.lock"
flock -n 9

export POC_LOCAL_DIR="$local_dir"
export KUBE_CONTEXT=${KUBE_CONTEXT:-kind-dtrack-poc}
export KUBECONFIG=${KUBECONFIG:-"$HOME/.kube/config"}
export TF_VAR_kubeconfig="$KUBECONFIG" TF_VAR_kube_context="$KUBE_CONTEXT"
export DTRACK_HOST=${DTRACK_HOST:-localhost}
export DTRACK_URL=${DTRACK_URL:-"https://$DTRACK_HOST:8443"}
export DTRACK_CA_FILE=${DTRACK_CA_FILE:-"$local_dir/tls.crt"}
export SSL_CERT_FILE="$DTRACK_CA_FILE"
export TF_VAR_ingress_host="$DTRACK_HOST"
export TF_VAR_dtrack_url="$DTRACK_URL"
export TF_VAR_tls_secret_name=${DTRACK_TLS_SECRET:-dtrack-tls}
export TF_VAR_admin_secret_name=${DTRACK_ADMIN_SECRET:-dtrack-bootstrap-admin}
export TF_VAR_vulnerability_secret_name=${DTRACK_SOURCE_SECRET:-dtrack-vulnerability-sources}
export TF_IN_AUTOMATION=true
unset TF_LOG TF_LOG_CORE TF_LOG_PROVIDER TF_LOG_PATH

kube=(kubectl --kubeconfig "$KUBECONFIG" --context "$KUBE_CONTEXT")
bootstrap_script=terraform/dependency-track/modules/bootstrap/bootstrap.sh
job_address='module.dependency_track.module.bootstrap[0].kubernetes_job_v1.this'

tf() {
  local phase=$1
  shift
  local command=$1
  shift
  local -a arguments=("$@")
  local directory="provisioning/dependency-track/$phase"
  if [[ $phase == cluster ]]; then
    directory=provisioning/cluster
  fi
  case "$command" in
    apply|plan|destroy)
      arguments+=("-var=kubeconfig=$KUBECONFIG" "-var=kube_context=$KUBE_CONTEXT")
      ;;
  esac
  TF_DATA_DIR="$local_dir/terraform-$phase" terraform -chdir="$directory" "$command" "${arguments[@]}"
}

init() {
  tf "$1" init -input=false -reconfigure -backend-config="path=$local_dir/$1.tfstate"
}

protected_file() {
  local mode
  mode=$(stat -Lc '%a' "$1")
  [[ -s $1 && $((8#$mode & 077)) == 0 ]] || {
    echo "Credential files must be nonempty and have mode 0600 or stricter." >&2
    exit 1
  }
}

publish_secret() {
  local name=$1
  shift
  "${kube[@]}" -n dependency-track create secret generic "$name" "$@" --dry-run=client -o yaml |
    "${kube[@]}" -n dependency-track apply --server-side --field-manager=dtrack-provisioning -f -
}

source_secret_revision() {
  export TF_VAR_vulnerability_secret_revision
  TF_VAR_vulnerability_secret_revision=$(
    "${kube[@]}" -n dependency-track get secret "$TF_VAR_vulnerability_secret_name" \
      -o 'jsonpath={.metadata.resourceVersion}'
  )
}

load_admin() {
  protected_file "$admin_file"
  DTRACK_ADMIN_PASSWORD=$(< "$admin_file")
  export DTRACK_ADMIN_PASSWORD
  export TF_VAR_dtrack_admin_password="$DTRACK_ADMIN_PASSWORD"
}

configuration_inputs() {
  export TF_VAR_sbom_namespace
  TF_VAR_sbom_namespace=$(tf infrastructure output -raw sbom_namespace)
  if [[ -z ${TF_VAR_dependency_track_url_internal:-} ]]; then
    TF_VAR_dependency_track_url_internal=$(tf infrastructure output -raw api_url_internal)
    export TF_VAR_dependency_track_url_internal
  fi
  export TF_VAR_wif_issuer
  TF_VAR_wif_issuer=$("${kube[@]}" get --raw /.well-known/openid-configuration | jq -er '.issuer | select(startswith("https://"))')
  if [[ -z ${TF_VAR_wif_jwks_url:-} ]]; then
    export TF_VAR_wif_jwks
    TF_VAR_wif_jwks=$("${kube[@]}" get --raw /openid/v1/jwks | jq -ceS 'select(.keys | length > 0) | .keys |= sort_by(.kid)')
  fi
  export TF_VAR_extension_configs
  TF_VAR_extension_configs=$(bash scripts/extension-configs.sh)
}

reconcile_missing_resources() {
  [[ -s $local_dir/configuration.tfstate ]] || return 0
  local missing
  missing=$(
    tf configuration show -json |
      jq -c '[.values.root_module.child_modules[]? |
        select(.address == "module.dependency_track_config") | .resources[] |
        select(.type == "dependencytrack_team" or .type == "dependencytrack_project"
          or .type == "dependencytrack_team_permissions" or .type == "dependencytrack_user_team_membership") |
        {address, kind: (if .type == "dependencytrack_project" then "project" else "team" end),
          id: (.values.team // .values.id)}]' |
      bash scripts/extension-configs.sh --missing-resources
  )
  if [[ -n $missing ]]; then
    local -a addresses
    mapfile -t addresses <<< "$missing"
    tf configuration state rm "${addresses[@]}"
  fi
}

check_cluster_state_split() {
  [[ -s $local_dir/infrastructure.tfstate ]] || return 0
  init infrastructure
  local resources
  resources=$(tf infrastructure state list)
  if grep -Eq '^(helm_release\.(ingress|kubernetes_replicator)\[|module\.cnpg_operator\.|kubernetes_namespace_v1\.stack\["(cnpg|ingress)-system"\]$)' <<< "$resources"; then
    echo "Cluster components are still in the infrastructure state. See docs/configuration.md for the state migration." >&2
    exit 1
  fi
}

case "$action" in
  cluster-install|cluster-plan|cluster-destroy)
    check_cluster_state_split
    init cluster
    case "$action" in
      cluster-install) tf cluster apply -input=false -auto-approve ;;
      cluster-plan) tf cluster plan -input=false ;;
      cluster-destroy)
        for phase in infrastructure configuration; do
          if [[ -s $local_dir/$phase.tfstate ]]; then
            init "$phase"
            resources=$(tf "$phase" state list)
            if [[ -n $resources ]]; then
              echo "Run make destroy before removing the cluster components." >&2
              exit 1
            fi
          fi
        done
        tf cluster destroy -input=false
        ;;
    esac
    exit
    ;;
esac

if [[ $DTRACK_URL != https://* ]]; then
  echo "DTRACK_URL must use verified HTTPS." >&2
  exit 1
fi

admin_file=${DTRACK_ADMIN_PASSWORD_FILE:-"$local_dir/admin-password"}
check_cluster_state_split
init infrastructure

case "$action" in
  install|dependency-track-install)
    : "${DTRACK_INITIAL_PASSWORD_FILE:?Supply the upstream initial admin password in a protected file}"
    protected_file "$DTRACK_INITIAL_PASSWORD_FILE"
    if [[ ! -e $admin_file && -z ${DTRACK_ADMIN_PASSWORD_FILE:-} ]]; then
      (set -o noclobber; openssl rand -hex 32 > "$admin_file")
    fi
    load_admin
    if [[ $action == install ]]; then
      init cluster
      tf cluster apply -input=false -auto-approve
    fi

    namespace=$("${kube[@]}" get namespace dependency-track --ignore-not-found -o name)
    if [[ -z $namespace ]]; then
      tf infrastructure apply -input=false -auto-approve -target='kubernetes_namespace_v1.stack["dependency-track"]'
    elif ! tf infrastructure state list | grep -Fx 'kubernetes_namespace_v1.stack["dependency-track"]' >/dev/null; then
      echo "The existing dependency-track namespace belongs to another installation. Use a fresh cluster or migrate the existing instance." >&2
      exit 1
    fi
    publish_secret "$TF_VAR_admin_secret_name" \
      --from-file="password=$admin_file" --from-file="initial-password=$DTRACK_INITIAL_PASSWORD_FILE"
    if [[ -n ${GITHUB_TOKEN_FILE:-} ]]; then
      protected_file "$GITHUB_TOKEN_FILE"
      publish_secret "$TF_VAR_vulnerability_secret_name" --from-file="DT_SECRET_GITHUB_TOKEN=$GITHUB_TOKEN_FILE"
    elif [[ -z $("${kube[@]}" -n dependency-track get secret "$TF_VAR_vulnerability_secret_name" --ignore-not-found -o name) ]]; then
      publish_secret "$TF_VAR_vulnerability_secret_name"
    fi
    source_secret_revision
    scripts/provision-local-tls.sh

    tf infrastructure apply -input=false -auto-approve
    status=0
    sh "$bootstrap_script" --check || status=$?
    if [[ $status == 3 ]]; then
      tf infrastructure apply -input=false -auto-approve "-replace=$job_address"
      sh "$bootstrap_script" --check
    elif [[ $status != 0 ]]; then
      exit "$status"
    fi

    init configuration
    configuration_inputs
    reconcile_missing_resources
    tf configuration apply -input=false -auto-approve
    ;;
  plan|dependency-track-plan)
    load_admin
    source_secret_revision
    if [[ $action == plan ]]; then
      init cluster
      tf cluster plan -input=false
    fi
    tf infrastructure plan -input=false
    init configuration
    configuration_inputs
    tf configuration plan -input=false
    ;;
  destroy)
    if [[ -s $local_dir/configuration.tfstate ]]; then
      init configuration
      if [[ -n $(tf configuration state list) ]]; then
        load_admin
        configuration_inputs
        reconcile_missing_resources
        tf configuration destroy -input=false
      fi
    fi
    tf infrastructure destroy -input=false
    ;;
  *) exit 2 ;;
esac
