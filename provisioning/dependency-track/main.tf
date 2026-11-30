locals {
  namespaces = toset(concat(
    ["cnpg-system", "dependency-track-db", "dependency-track", "sbom-operator"],
    var.install_ingress_controller ? ["ingress-system"] : []
  ))
}

resource "kubernetes_namespace_v1" "stack" {
  for_each = local.namespaces

  metadata {
    name = each.key
  }
}

resource "helm_release" "ingress" {
  count = var.install_ingress_controller ? 1 : 0

  name       = "traefik"
  namespace  = kubernetes_namespace_v1.stack["ingress-system"].metadata[0].name
  repository = "https://traefik.github.io/charts"
  chart      = "traefik"
  version    = "43.0.0"
  wait       = true
  timeout    = 600

  values = [yamlencode({
    image        = { tag = "v3.8.0" }
    service      = { spec = { type = "NodePort" } }
    ingressClass = { name = var.ingress_class, isDefaultClass = false }
    ports = {
      web = {
        expose = { default = false }
      }
      websecure = { nodePort = var.ingress_https_node_port }
    }
    providers = {
      kubernetesCRD     = { enabled = false }
      kubernetesIngress = { ingressClass = var.ingress_class }
    }
    api = { dashboard = false }
  })]
}

module "cnpg_operator" {
  source    = "../../terraform/cnpg-operator"
  namespace = kubernetes_namespace_v1.stack["cnpg-system"].metadata[0].name
}

module "cnpg_cluster" {
  source = "../../terraform/cnpg-cluster"

  namespace      = kubernetes_namespace_v1.stack["dependency-track-db"].metadata[0].name
  cluster_name   = "dtrack-db"
  database_name  = "dtrack"
  database_owner = "dtrack"
  image          = var.postgres_image
  instances      = var.postgres_instances
  storage_class  = var.postgres_storage_class
  storage_size   = var.postgres_storage_size
  cluster_domain = var.cluster_domain

  depends_on = [module.cnpg_operator]
}

module "database_secret" {
  source = "../../terraform/secret-sync"

  source_namespace = kubernetes_namespace_v1.stack["dependency-track-db"].metadata[0].name
  source_secret    = module.cnpg_cluster.app_secret_name
  target_namespace = kubernetes_namespace_v1.stack["dependency-track"].metadata[0].name
  target_secret    = "dtrack-database"

  depends_on = [module.cnpg_cluster]
}

module "dependency_track" {
  source = "../../terraform/dependency-track"

  namespace            = kubernetes_namespace_v1.stack["dependency-track"].metadata[0].name
  database_host        = module.cnpg_cluster.rw_service_fqdn
  database_name        = module.cnpg_cluster.database_name
  database_secret_name = "dtrack-database"
  cluster_domain       = var.cluster_domain
  ingress_host         = var.ingress_host
  ingress_class        = var.ingress_class
  tls_secret_name      = var.tls_secret_name
  api_resources        = var.api_resources
  frontend_resources   = var.frontend_resources
  storage_class        = var.api_storage_class
  storage_size         = var.api_storage_size

  depends_on = [module.database_secret, helm_release.ingress]
}

module "sbom_operator" {
  source = "../../terraform/sbom-operator"

  namespace              = kubernetes_namespace_v1.stack["sbom-operator"].metadata[0].name
  dependency_track_url   = module.dependency_track.api_url
  api_key_secret_name    = var.api_key_secret_name
  cluster_id             = var.cluster_id
  scan_schedule          = var.scan_schedule
  resources              = var.sbom_resources
  fallback_pull_secret   = var.fallback_pull_secret
  registry_proxies       = var.registry_proxies
  insecure_http_registry = var.insecure_http_registry

  depends_on = [module.dependency_track]
}
