terraform {
  required_providers {
    local = {
      source = "hashicorp/local"
    }
  }
}

variable "prenom" {
  type    = string
  default = "Monde"
}

resource "local_file" "salut" {
  filename = "${path.module}/salut.txt"
  content  = "Bonjour, ${var.prenom} !"
}

output "chemin" {
  value = local_file.salut.filename
}
