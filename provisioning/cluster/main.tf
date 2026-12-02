locals {
  namespaces = toset(concat(
    ["cnpg-system"],
    var.install_ingress_controller ? ["ingress-system"] : [],
    var.install_kubernetes_replicator ? ["replicator-system"] : []
  ))
}

resource "kubernetes_namespace_v1" "stack" {
  for_each = local.namespaces

  metadata {
    name = each.key
  }
}

resource "helm_release" "ingress" {
  count = var.install_ingress_controller ? 1 : 0

  name       = "traefik"
  namespace  = kubernetes_namespace_v1.stack["ingress-system"].metadata[0].name
  repository = "https://traefik.github.io/charts"
  chart      = "traefik"
  version    = "43.0.0"
  wait       = true
  timeout    = 600

  values = [yamlencode({
    image        = { tag = "v3.8.0" }
    service      = { spec = { type = "NodePort" } }
    ingressClass = { name = var.ingress_class, isDefaultClass = false }
    ports = {
      web = {
        expose = { default = false }
      }
      websecure = { nodePort = var.ingress_https_node_port }
    }
    providers = {
      kubernetesCRD     = { enabled = false }
      kubernetesIngress = { ingressClass = var.ingress_class }
    }
    api = { dashboard = false }
  })]
}

module "cnpg_operator" {
  source    = "../../terraform/cnpg-operator"
  namespace = kubernetes_namespace_v1.stack["cnpg-system"].metadata[0].name
}

resource "helm_release" "kubernetes_replicator" {
  count = var.install_kubernetes_replicator ? 1 : 0

  name       = "kubernetes-replicator"
  namespace  = kubernetes_namespace_v1.stack["replicator-system"].metadata[0].name
  repository = "https://helm.mittwald.de"
  chart      = "kubernetes-replicator"
  version    = "2.12.6"
  wait       = true
  timeout    = 600

  values = [yamlencode({
    replicationEnabled = {
      secrets         = true
      configMaps      = false
      roles           = false
      roleBindings    = false
      serviceAccounts = false
    }
  })]
}
