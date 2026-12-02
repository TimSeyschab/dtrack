locals {
  namespaces = toset(["dependency-track-db", "dependency-track", var.sbom_namespace])
}

resource "kubernetes_namespace_v1" "stack" {
  for_each = local.namespaces

  metadata {
    name = each.key
    annotations = each.key == "dependency-track" ? {
      "replicator.v1.mittwald.de/allow-push-from" = "dependency-track-db"
    } : {}
  }
}

module "cnpg_cluster" {
  source = "../../../terraform/cnpg-cluster"

  namespace      = kubernetes_namespace_v1.stack["dependency-track-db"].metadata[0].name
  cluster_name   = "dtrack-db"
  database_name  = "dtrack"
  database_owner = "dtrack"
  image          = var.postgres_image
  instances      = var.postgres_instances
  storage_class  = var.postgres_storage_class
  storage_size   = var.postgres_storage_size
  cluster_domain = var.cluster_domain
}

resource "kubernetes_annotations" "database_secret" {
  api_version = "v1"
  kind        = "Secret"

  metadata {
    name      = module.cnpg_cluster.app_secret_name
    namespace = kubernetes_namespace_v1.stack["dependency-track-db"].metadata[0].name
  }

  annotations = {
    "replicator.v1.mittwald.de/replicate-to" = kubernetes_namespace_v1.stack["dependency-track"].metadata[0].name
    "replicator.v1.mittwald.de/strip-labels" = "true"
  }

  depends_on = [module.cnpg_cluster]
}

module "dependency_track" {
  source = "../../../terraform/dependency-track"

  vulnerability_secret_name     = var.vulnerability_secret_name
  vulnerability_secret_revision = var.vulnerability_secret_revision
  namespace                     = kubernetes_namespace_v1.stack["dependency-track"].metadata[0].name
  database_host                 = module.cnpg_cluster.rw_service_fqdn
  database_name                 = module.cnpg_cluster.database_name
  database_secret_name          = module.cnpg_cluster.app_secret_name
  cluster_domain                = var.cluster_domain
  ingress_host                  = var.ingress_host
  ingress_class                 = var.ingress_class
  tls_secret_name               = var.tls_secret_name
  api_resources                 = var.api_resources
  frontend_resources            = var.frontend_resources
  storage_class                 = var.api_storage_class
  storage_size                  = var.api_storage_size

  bootstrap_secret_name = var.admin_secret_name
  bootstrap_api_url     = var.bootstrap_api_url

  depends_on = [kubernetes_annotations.database_secret]
}

moved {
  from = module.dependency_track_bootstrap.kubernetes_job_v1.this
  to   = module.dependency_track.module.bootstrap[0].kubernetes_job_v1.this
}
