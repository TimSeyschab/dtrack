variable "kubeconfig" {
  type    = string
  default = "~/.kube/config"
}

variable "kube_context" {
  type    = string
  default = "kind-dtrack-poc"
}

variable "sbom_resources" {
  type    = object({ requests = map(string), limits = map(string) })
  default = { requests = { cpu = "250m", memory = "256Mi" }, limits = { cpu = "2", memory = "2Gi" } }
}

variable "scan_schedule" {
  type    = string
  default = "0 * * * *"
}

variable "cluster_id" {
  type    = string
  default = "dtrack-poc"
}

variable "parent_project" {
  type    = string
  default = "dtrack-poc-images"
}

variable "fallback_pull_secret" {
  type    = string
  default = ""
}

variable "registry_proxies" {
  type    = list(string)
  default = []
}

variable "insecure_http_registry" {
  type    = bool
  default = false
}

variable "dtrack_url" {
  type = string
}

variable "dtrack_admin_password" {
  type      = string
  sensitive = true
  ephemeral = true
}

variable "dependency_track_url_internal" {
  type = string
}

variable "sbom_namespace" {
  type    = string
  default = "sbom-operator"
}

variable "sbom_service_account" {
  type    = string
  default = "sbom-operator"
}

variable "dtrack_service_account" {
  type    = string
  default = "sbom-operator"
}

variable "wif_provider" {
  type    = string
  default = "kind-dev"
}

variable "wif_audience" {
  type    = string
  default = "dependency-track-kind"
}

variable "wif_issuer" {
  type = string
}

variable "wif_jwks" {
  type    = string
  default = null
}

variable "wif_jwks_url" {
  type    = string
  default = null
}

variable "session_lifetime_seconds" {
  type    = number
  default = 900
}

variable "token_expiration_seconds" {
  type    = number
  default = 3600
}

variable "operator_suspended" {
  type    = bool
  default = false
}

variable "teams" {
  type    = map(set(string))
  default = {}
}

variable "users" {
  type = map(object({
    fullname    = string
    email       = string
    teams       = optional(set(string), [])
    permissions = optional(set(string), [])
  }))
  default = {}
}

variable "user_passwords" {
  type      = map(string)
  sensitive = true
  default   = {}
}

variable "extension_configs" {
  type = map(string)
}
