terraform {
  required_version = ">= 1.12.0, < 2.0.0"

  required_providers {
    dependencytrack = {
      source  = "ottramst/dependencytrack"
      version = ">= 0.7.0, < 0.8.0"
    }
  }
}
