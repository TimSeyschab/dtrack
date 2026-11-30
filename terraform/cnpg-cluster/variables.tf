variable "namespace" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "database_name" {
  type = string
}

variable "database_owner" {
  type = string
}

variable "image" {
  type    = string
  default = "ghcr.io/cloudnative-pg/postgresql:17.11-202608170816-standard-trixie@sha256:91e0de662d53895a45f1396f4ee1a75daeb0c26fc87853afc9c8f43e01fdaa21"
}

variable "instances" {
  type    = number
  default = 1
}

variable "storage_class" {
  type    = string
  default = ""
}

variable "storage_size" {
  type    = string
  default = "10Gi"
}

variable "cluster_domain" {
  type    = string
  default = "cluster.local"
}
