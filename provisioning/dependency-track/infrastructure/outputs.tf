output "api_url_internal" {
  value = module.dependency_track.api_url
}

output "ingress_host" {
  value = var.ingress_host
}

output "tls_secret_name" {
  value = var.tls_secret_name
}

output "sbom_namespace" {
  value = var.sbom_namespace
}
