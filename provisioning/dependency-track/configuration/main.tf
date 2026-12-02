module "dependency_track_config" {
  source = "../../../terraform/dependency-track/modules/config"

  parent_project    = var.parent_project
  teams             = var.teams
  users             = var.users
  user_passwords    = var.user_passwords
  extension_configs = var.extension_configs
  workloads = {
    (var.wif_provider) = {
      issuer                   = var.wif_issuer
      audience                 = var.wif_audience
      jwks                     = var.wif_jwks
      jwks_url                 = var.wif_jwks_url
      session_lifetime_seconds = var.session_lifetime_seconds
      namespace                = var.sbom_namespace
      kubernetes_account       = var.sbom_service_account
      dependency_track_account = var.dtrack_service_account
      suspended                = var.operator_suspended
    }
  }
}

module "sbom_operator" {
  source = "../../../terraform/sbom-operator"

  namespace                = var.sbom_namespace
  service_account_name     = var.sbom_service_account
  dependency_track_url     = var.dependency_track_url_internal
  parent_project_id        = module.dependency_track_config.parent_project_id
  wif_provider             = var.wif_provider
  dtrack_service_account   = module.dependency_track_config.workload_service_accounts[var.wif_provider]
  wif_audience             = var.wif_audience
  token_expiration_seconds = var.token_expiration_seconds
  cluster_id               = var.cluster_id
  scan_schedule            = var.scan_schedule
  resources                = var.sbom_resources
  fallback_pull_secret     = var.fallback_pull_secret
  registry_proxies         = var.registry_proxies
  insecure_http_registry   = var.insecure_http_registry
}

output "cluster_id" {
  value = var.cluster_id
}
