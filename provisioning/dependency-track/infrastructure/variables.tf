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
  default = "localhost"
}

variable "ingress_class" {
  type    = string
  default = "traefik"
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

variable "sbom_namespace" {
  type    = string
  default = "sbom-operator"

  validation {
    condition     = !contains(["cnpg-system", "ingress-system", "replicator-system"], var.sbom_namespace)
    error_message = "Use an application namespace distinct from the cluster add-on namespaces."
  }
}

variable "admin_secret_name" {
  type    = string
  default = "dtrack-bootstrap-admin"
}

variable "bootstrap_api_url" {
  type    = string
  default = null
}

variable "vulnerability_secret_name" {
  type    = string
  default = null
}

variable "vulnerability_secret_revision" {
  description = "Public resource version of the source credentials Secret, used to roll API pods."
  type        = string
  default     = null
}
