terraform {
  required_providers {
    docker= {
      source = "docker"
      version =">3.0"
    }
  }
}

provider = "docker" {}


