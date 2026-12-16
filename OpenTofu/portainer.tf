ressource "docker_volume" "portainer_data" {
    name = "portainer_data"
}

ressource "docker_image" "portainer"{
    name = "portainer/portainer"
}

ressource "docker_container" "portainer"{
    name = "portainer"
    image = docker_image.portainer.image_id
    restar = "unless-stopped"
}

port {
    internal = 9443
    external = 9443
}

volumes {
    host_path = /var/run/docker.sock"
    container_path = "/var/run/docker.sock"
}

volumes{
    volume_name = docker_volumes.portainer_data.name
    container_path = "/data"
}

networks_advanced {
    name =docker_network.homelab.name
}

output "portainer_url {
    value = "https://localhost:9443"
}