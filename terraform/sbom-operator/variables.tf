variable "namespace" {
  type = string
}

variable "dependency_track_url" {
  type = string
}

variable "cluster_id" {
  type = string
}

variable "scan_schedule" {
  type    = string
  default = "0 * * * *"

  validation {
    condition     = length(regexall("[^[:space:]]+", var.scan_schedule)) == 5
    error_message = "Use a five-field cron expression (minute, hour, day, month, weekday)."
  }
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

variable "resources" {
  type    = object({ requests = map(string), limits = map(string) })
  default = { requests = { cpu = "250m", memory = "256Mi" }, limits = { cpu = "2", memory = "2Gi" } }
}

variable "service_account_name" {
  type = string
}

variable "parent_project_id" {
  type = string
}

variable "wif_provider" {
  type = string
}

variable "dtrack_service_account" {
  type = string
}

variable "wif_audience" {
  type = string
}

variable "token_expiration_seconds" {
  type = number
  validation {
    condition     = var.token_expiration_seconds >= 600 && floor(var.token_expiration_seconds) == var.token_expiration_seconds
    error_message = "The projected token lifetime must be an integer of at least 600 seconds."
  }
}
