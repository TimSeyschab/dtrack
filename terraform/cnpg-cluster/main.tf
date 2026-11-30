resource "helm_release" "this" {
  name      = var.cluster_name
  namespace = var.namespace
  chart     = "${path.module}/chart"
  version   = yamldecode(file("${path.module}/chart/Chart.yaml")).version
  wait      = true
  timeout   = 900

  values = [yamlencode({
    clusterName  = var.cluster_name
    image        = var.image
    instances    = var.instances
    database     = var.database_name
    owner        = var.database_owner
    storageClass = var.storage_class
    storageSize  = var.storage_size
  })]
}

output "app_secret_name" {
  value = "${var.cluster_name}-app"
}

output "rw_service_fqdn" {
  value = "${var.cluster_name}-rw.${var.namespace}.svc.${var.cluster_domain}"
}

output "database_name" {
  value = var.database_name
}
