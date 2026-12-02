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

variable "workloads" {
  type = map(object({
    issuer                   = string
    audience                 = string
    jwks                     = optional(string)
    jwks_url                 = optional(string)
    session_lifetime_seconds = optional(number, 900)
    namespace                = string
    kubernetes_account       = string
    dependency_track_account = string
    suspended                = optional(bool, false)
  }))
  validation {
    condition = alltrue([
      for workload in values(var.workloads) :
      can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", workload.namespace)) &&
      can(regex("^[a-z0-9]([-.a-z0-9]*[a-z0-9])?$", workload.kubernetes_account))
    ])
    error_message = "Use concrete Kubernetes namespace and service account names for every binding."
  }
}

variable "parent_project" {
  type = string
}

variable "extension_configs" {
  description = "Complete JSON configurations, including existing settings and secret references."
  type        = map(string)
  validation {
    condition     = toset(keys(var.extension_configs)) == toset(["nvd", "github", "osv"])
    error_message = "Supply the full NVD, GitHub and OSV extension configurations."
  }
}
