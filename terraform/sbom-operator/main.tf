resource "helm_release" "this" {
  name       = "sbom-operator"
  namespace  = var.namespace
  repository = "https://ckotzbauer.github.io/helm-charts"
  chart      = "sbom-operator"
  version    = "0.51.2"
  wait       = true
  timeout    = 600

  values = [yamlencode({
    image          = { tag = "0.50.2@sha256:9ab79273b74380de78f3eeb3d52e167baccedd0e8c15d0ac4b3edc69ed175d7b" }
    resources      = var.resources
    serviceAccount = { create = true, name = var.service_account_name }
    extraVolumes = [{
      name = "dtrack-token"
      projected = {
        sources = [{
          serviceAccountToken = {
            audience          = var.wif_audience
            expirationSeconds = var.token_expiration_seconds
            path              = "token"
          }
        }]
      }
    }]
    extraVolumeMounts = [{
      name      = "dtrack-token"
      mountPath = "/var/run/secrets/dependency-track"
      readOnly  = true
    }]
    args = {
      cron                                = "0 ${join(" ", regexall("[^[:space:]]+", var.scan_schedule))}"
      targets                             = "dtrack"
      format                              = "cyclonedxjson"
      format-version                      = "1.6"
      dtrack-base-url                     = var.dependency_track_url
      dtrack-default-parent-project       = var.parent_project_id
      dtrack-wif-token-file               = "/var/run/secrets/dependency-track/token"
      dtrack-wif-provider                 = var.wif_provider
      dtrack-wif-service-account          = var.dtrack_service_account
      kubernetes-cluster-id               = var.cluster_id
      dtrack-kubernetes-cluster-id-mode   = "tag"
      dtrack-manage-project-active-status = "true"
      dtrack-label-tag-matcher            = "^team$"
    }
    envVars = [
      { name = "SBOM_FALLBACK_PULL_SECRET", value = var.fallback_pull_secret },
      { name = "SBOM_REGISTRY_PROXY", value = join(",", var.registry_proxies) },
      { name = "INSECURE_HTTP_REGISTRY", value = tostring(var.insecure_http_registry) }
    ]
  })]
}
