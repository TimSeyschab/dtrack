variable "kubeconfig" {
  type    = string
  default = "~/.kube/config"
}

variable "kube_context" {
  type    = string
  default = "kind-dtrack-poc"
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

variable "install_kubernetes_replicator" {
  description = "Install the Mittwald controller. Disable if a compatible controller already watches both application namespaces."
  type        = bool
  default     = true
}
