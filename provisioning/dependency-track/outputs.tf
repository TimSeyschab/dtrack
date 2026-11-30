output "api_url_internal" {
  value = module.dependency_track.api_url
}

output "ingress_host" {
  value = var.ingress_host
}

output "tls_secret_name" {
  value = var.tls_secret_name
}

output "parent_project" {
  value = var.parent_project
}

output "api_key_secret_name" {
  value = var.api_key_secret_name
}

output "cluster_id" {
  value = var.cluster_id
}
