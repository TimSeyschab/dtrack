provider "helm" {
  kubernetes {
    config_path    = pathexpand(var.kubeconfig)
    config_context = var.kube_context
  }
}

provider "dependencytrack" {
  endpoint = var.dtrack_url
  username = "admin"
  password = var.dtrack_admin_password
}
