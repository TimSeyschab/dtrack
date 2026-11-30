resource "helm_release" "this" {
  name       = "sbom-operator"
  namespace  = var.namespace
  repository = "https://ckotzbauer.github.io/helm-charts"
  chart      = "sbom-operator"
  version    = "0.51.2"
  # The application bootstrap publishes the key after the API server is available.
  wait = false

  values = [yamlencode({
    image     = { tag = "0.50.2@sha256:9ab79273b74380de78f3eeb3d52e167baccedd0e8c15d0ac4b3edc69ed175d7b" }
    resources = var.resources
    args = {
      cron                                = "0 ${join(" ", regexall("[^[:space:]]+", var.scan_schedule))}"
      targets                             = "dtrack"
      format                              = "cyclonedxjson"
      format-version                      = "1.6"
      dtrack-base-url                     = var.dependency_track_url
      kubernetes-cluster-id               = var.cluster_id
      dtrack-kubernetes-cluster-id-mode   = "tag"
      dtrack-manage-project-active-status = "true"
      dtrack-label-tag-matcher            = "^team$"
    }
    envVars = [
      {
        name      = "SBOM_DTRACK_API_KEY"
        valueFrom = { secretKeyRef = { name = var.api_key_secret_name, key = "api-key" } }
      },
      {
        name      = "SBOM_DTRACK_DEFAULT_PARENT_PROJECT"
        valueFrom = { secretKeyRef = { name = var.api_key_secret_name, key = "parent-project-uuid" } }
      },
      { name = "SBOM_FALLBACK_PULL_SECRET", value = var.fallback_pull_secret },
      { name = "SBOM_REGISTRY_PROXY", value = join(",", var.registry_proxies) },
      { name = "INSECURE_HTTP_REGISTRY", value = tostring(var.insecure_http_registry) }
    ]
  })]
}
