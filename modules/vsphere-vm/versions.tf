terraform {
  required_version = ">= 1.16.7, < 2.0.0"

  required_providers {
    vsphere = {
      source  = "vmware/vsphere"
      version = ">= 2.14.2, < 3.0.0"
    }

    external = {
      source  = "hashicorp/external"
      version = "= 2.4.2"
    }
  }
}
