resource "helm_release" "this" {
  name      = "dtrack-db-secret-sync"
  namespace = var.target_namespace
  chart     = "${path.module}/chart"
  wait      = true
  timeout   = 900

  values = [yamlencode({
    sourceNamespace = var.source_namespace
    sourceSecret    = var.source_secret
    targetSecret    = var.target_secret
    script          = file("${path.module}/sync.py")
  })]
}
