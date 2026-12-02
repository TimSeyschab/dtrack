terraform {
  required_version = ">= 1.12.0, < 2.0.0"
  backend "local" {}
  required_providers {
    dependencytrack = {
      source  = "ottramst/dependencytrack"
      version = "= 0.7.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "= 2.17.0"
    }

  }
}
