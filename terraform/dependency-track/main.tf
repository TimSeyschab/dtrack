locals {
  db_settings = {
    ALPINE_DATABASE_MODE   = "external"
    ALPINE_DATABASE_DRIVER = "org.postgresql.Driver"
    ALPINE_DATABASE_URL    = "jdbc:postgresql://${var.database_host}:5432/${var.database_name}?sslmode=require"
  }
  db_keys = {
    ALPINE_DATABASE_USERNAME = "username"
    ALPINE_DATABASE_PASSWORD = "password"
  }
}

resource "helm_release" "this" {
  name       = "dependency-track"
  namespace  = var.namespace
  repository = "https://dependencytrack.github.io/helm-charts"
  chart      = "dependency-track"
  version    = "1.8.0"
  wait       = true
  timeout    = 1200

  values = [yamlencode({
    apiServer = {
      image     = { tag = "sha256:a936a5560df5647db11942775941d5f9e3d84eac5dab7848fd3f2b2165cf0e7e" }
      resources = var.api_resources
      persistentVolume = {
        enabled   = true
        className = var.storage_class
        size      = var.storage_size
      }
      extraEnv = concat(
        [for name, value in local.db_settings : { name = name, value = value }],
        [for name, key in local.db_keys : {
          name      = name
          valueFrom = { secretKeyRef = { name = var.database_secret_name, key = key } }
        }]
      )
    }
    frontend = {
      image      = { tag = "sha256:3ca8ca16bce633525a12b535803cc046a0870dfb6ea0c78904e9b130534bf696" }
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

output "api_url" {
  value = "http://dependency-track-api-server.${var.namespace}.svc.${var.cluster_domain}:8080"
}
