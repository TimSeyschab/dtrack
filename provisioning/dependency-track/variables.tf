variable "kubeconfig" {
  type    = string
  default = "~/.kube/config"
}

variable "kube_context" {
  type    = string
  default = "kind-dtrack-poc"
}

variable "cluster_domain" {
  type    = string
  default = "cluster.local"
}

variable "postgres_image" {
  type    = string
  default = "ghcr.io/cloudnative-pg/postgresql:17.11-202608170816-standard-trixie@sha256:91e0de662d53895a45f1396f4ee1a75daeb0c26fc87853afc9c8f43e01fdaa21"
}

variable "postgres_instances" {
  type    = number
  default = 1
}

variable "postgres_storage_class" {
  type    = string
  default = "standard"
}

variable "postgres_storage_size" {
  type    = string
  default = "10Gi"
}

variable "ingress_host" {
  type    = string
  default = "dtrack.localhost"
}

variable "ingress_class" {
  type    = string
  default = "traefik"
}

variable "install_ingress_controller" {
  type    = bool
  default = true
}

variable "ingress_https_node_port" {
  type    = number
  default = 30443
}

variable "tls_secret_name" {
  type    = string
  default = "dtrack-tls"
}

variable "api_resources" {
  type    = object({ requests = map(string), limits = map(string) })
  default = { requests = { cpu = "2", memory = "8Gi" }, limits = { cpu = "4", memory = "8Gi" } }
}

variable "frontend_resources" {
  type    = object({ requests = map(string), limits = map(string) })
  default = { requests = { cpu = "100m", memory = "64Mi" }, limits = { cpu = "500m", memory = "128Mi" } }
}

variable "api_storage_class" {
  type    = string
  default = "standard"
}

variable "api_storage_size" {
  type    = string
  default = "10Gi"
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

variable "api_key_secret_name" {
  type    = string
  default = "dtrack-sbom-api"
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
