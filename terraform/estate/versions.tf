terraform {
  required_version = ">= 1.0.0, < 2.0"
  required_providers {
    ibm = {
      source  = "IBM-Cloud/ibm"
      version = "2.8.1"
    }
  }
}

provider "ibm" {
  region = var.region
}

# The recovery region (series 7 and 9).
provider "ibm" {
  alias  = "south"
  region = var.recovery_region
}
