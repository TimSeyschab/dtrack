variable "namespace" {
  type = string
}

variable "api_url" {
  type = string
}

variable "secret_name" {
  type = string
}

variable "image" {
  type    = string
  default = "docker.io/alpine/k8s:1.35.0@sha256:18bc02c1e0df04451f4f9194eb7b7341c1165da5495459b52f85f72fb9545032"
}

resource "kubernetes_job_v1" "this" {
  metadata {
    name      = "dependency-track-bootstrap"
    namespace = var.namespace
  }

  wait_for_completion = true
  timeouts {
    create = "12m"
  }

  spec {
    active_deadline_seconds = 660
    backoff_limit           = 0

    template {
      metadata {}
      spec {
        automount_service_account_token = false
        restart_policy                  = "Never"

        container {
          name    = "bootstrap"
          image   = var.image
          command = ["/bin/sh", "-c", join("\n", [file("${path.module}/api.sh"), file("${path.module}/bootstrap.sh")])]

          env {
            name  = "DTRACK_URL"
            value = var.api_url
          }
          env {
            name = "DTRACK_ADMIN_PASSWORD"
            value_from {
              secret_key_ref {
                name = var.secret_name
                key  = "password"
              }
            }
          }
          env {
            name = "DTRACK_INITIAL_PASSWORD"
            value_from {
              secret_key_ref {
                name = var.secret_name
                key  = "initial-password"
              }
            }
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            run_as_non_root            = true
            run_as_user                = 65532
            capabilities {
              drop = ["ALL"]
            }
          }
          resources {
            requests = { cpu = "50m", memory = "32Mi" }
            limits   = { cpu = "250m", memory = "64Mi" }
          }
        }
      }
    }
  }
}
