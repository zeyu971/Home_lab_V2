resource "docker_volume" "portainer_data" {
  name = "portainer_data"
}

resource "docker_image" "portainer" {
  name = "portainer/portainer-ce:lts"
}

resource "docker_container" "portainer" {
  name    = "portainer"
  image   = docker_image.portainer.image_id
  restart = "unless-stopped"

  ports {
    internal = 9443
    external = 9443
  }

  volumes {
    host_path      = "/var/run/docker.sock"
    container_path = "/var/run/docker.sock"
  }

  volumes {
    volume_name    = docker_volume.portainer_data.name
    container_path = "/data"
  }

  networks_advanced {
    name = docker_network.homelab.name
  }
}

output "portainer_url" {
  value = "https://localhost:9443"
}