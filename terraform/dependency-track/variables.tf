variable "namespace" {
  type = string
}

variable "database_host" {
  type = string
}

variable "database_name" {
  type = string
}

variable "database_secret_name" {
  type = string
}

variable "cluster_domain" {
  type    = string
  default = "cluster.local"
}

variable "ingress_host" {
  type = string
}

variable "ingress_class" {
  type = string
}

variable "tls_secret_name" {
  type = string
}

variable "api_resources" {
  type    = object({ requests = map(string), limits = map(string) })
  default = { requests = { cpu = "2", memory = "8Gi" }, limits = { cpu = "4", memory = "8Gi" } }
}

variable "frontend_resources" {
  type    = object({ requests = map(string), limits = map(string) })
  default = { requests = { cpu = "100m", memory = "64Mi" }, limits = { cpu = "500m", memory = "128Mi" } }
}

variable "storage_class" {
  type    = string
  default = ""
}

variable "storage_size" {
  type    = string
  default = "10Gi"
}
