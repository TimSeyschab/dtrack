resource "dependencytrack_team" "this" {
  for_each = var.teams

  name = each.key
}

resource "dependencytrack_team_permissions" "this" {
  for_each = var.teams

  team        = dependencytrack_team.this[each.key].id
  permissions = each.value
}

resource "dependencytrack_managed_user" "this" {
  for_each = var.users

  username              = each.key
  fullname              = each.value.fullname
  email                 = each.value.email
  password              = var.user_passwords[each.key]
  force_password_change = true

  lifecycle {
    ignore_changes = [force_password_change, password]
  }
}

resource "dependencytrack_managed_user_permissions" "this" {
  for_each = var.users

  user        = dependencytrack_managed_user.this[each.key].username
  permissions = each.value.permissions
}

resource "dependencytrack_user_team_membership" "this" {
  for_each = {
    for membership in flatten([
      for user, config in var.users : [
        for team in config.teams : { user = user, team = team }
      ]
    ]) : jsonencode([membership.user, membership.team]) => membership
  }

  username = dependencytrack_managed_user.this[each.value.user].username
  team     = dependencytrack_team.this[each.value.team].id
}

resource "dependencytrack_service_account" "operator" {
  for_each = var.workloads

  name      = each.value.dependency_track_account
  suspended = each.value.suspended
}

resource "dependencytrack_managed_user_permissions" "operator" {
  for_each = var.workloads

  user = dependencytrack_service_account.operator[each.key].username
  permissions = [
    "BOM_UPLOAD",
    "PROJECT_CREATION_UPLOAD",
    "PORTFOLIO_MANAGEMENT_UPDATE",
    "VIEW_PORTFOLIO",
  ]
}

resource "dependencytrack_workload_identity_provider" "operator" {
  for_each = var.workloads

  name                     = each.key
  type                     = "OIDC"
  issuer                   = each.value.issuer
  audience                 = each.value.audience
  jwks                     = each.value.jwks
  jwks_url                 = each.value.jwks_url
  session_lifetime_seconds = each.value.session_lifetime_seconds
}

resource "dependencytrack_workload_identity_binding" "operator" {
  for_each = var.workloads

  provider_name   = dependencytrack_workload_identity_provider.operator[each.key].name
  service_account = dependencytrack_service_account.operator[each.key].name
  subject         = "system:serviceaccount:${each.value.namespace}:${each.value.kubernetes_account}"

  depends_on = [dependencytrack_managed_user_permissions.operator]
}

resource "dependencytrack_project" "parent" {
  name       = var.parent_project
  version    = "1"
  classifier = "APPLICATION"
  active     = true
}

resource "dependencytrack_policy" "critical" {
  name            = "Severity = CRITICAL"
  operator        = "ALL"
  violation_state = "FAIL"
  conditions      = [{ subject = "SEVERITY", operator = "IS", value = "CRITICAL" }]
}

resource "dependencytrack_extension_config" "vulnerability_source" {
  for_each = var.extension_configs

  extension_point = "vuln-data-source"
  extension       = each.key
  config          = each.value
}

output "parent_project_id" {
  value = dependencytrack_project.parent.id
}

output "workload_service_accounts" {
  value = {
    for name, binding in dependencytrack_workload_identity_binding.operator : name => binding.service_account
  }
}
