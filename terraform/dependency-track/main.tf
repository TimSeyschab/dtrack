resource "helm_release" "this" {
  name       = "dependency-track"
  namespace  = var.namespace
  repository = "oci://ghcr.io/dependencytrack/helm-charts"
  chart      = "dependency-track"
  version    = "2.10.0"
  wait       = true
  timeout    = 1200

  values = [yamlencode({
    fullnameOverride = "dependency-track"
    database = {
      jdbcUrl        = "jdbc:postgresql://${var.database_host}:5432/${var.database_name}?sslmode=require"
      existingSecret = { name = var.database_secret_name }
    }
    fileStorage = {
      provider = "local"
      local    = { storageClassName = var.storage_class, size = var.storage_size }
    }
    secretManagement = { provider = "env" }
    apiServer = {
      web = { resources = var.api_resources }
      podAnnotations = var.vulnerability_secret_revision == null ? {} : {
        "dependency-track.io/vulnerability-secret-revision" = var.vulnerability_secret_revision
      }
      extraEnvFrom = var.vulnerability_secret_name == null ? [] : [
        { secretRef = { name = var.vulnerability_secret_name } }
      ]
    }
    frontend = {
      apiBaseUrl = ""
      resources  = var.frontend_resources
    }
    ingress = {
      enabled          = true
      hostname         = var.ingress_host
      ingressClassName = var.ingress_class
      tls              = [{ secretName = var.tls_secret_name, hosts = [var.ingress_host] }]
    }
  })]
}

locals {
  api_url = "http://dependency-track-api-server.${var.namespace}.svc.${var.cluster_domain}:8080"
}

module "bootstrap" {
  source = "./modules/bootstrap"
  count  = var.bootstrap_secret_name == null ? 0 : 1

  namespace   = var.namespace
  api_url     = coalesce(var.bootstrap_api_url, local.api_url)
  secret_name = var.bootstrap_secret_name

  depends_on = [helm_release.this]
}

output "api_url" {
  value = local.api_url
}
