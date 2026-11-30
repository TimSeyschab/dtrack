resource "helm_release" "this" {
  name       = "cnpg"
  namespace  = var.namespace
  repository = "https://cloudnative-pg.github.io/charts"
  chart      = "cloudnative-pg"
  version    = "0.29.2"
  wait       = true
  timeout    = 600

  values = [yamlencode({
    crds  = { create = true }
    image = { tag = "1.30.2" }
  })]
}
