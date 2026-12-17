# OpenTofu – Homelab Docker

Déploiement de l'infrastructure Docker du homelab avec [OpenTofu](https://opentofu.org), le fork open source de Terraform.

Ce projet crée :
- un réseau Docker `homelab`
- un conteneur **Portainer CE** (interface web de gestion Docker), avec son volume de données

## Sommaire

- [Prérequis](#prérequis)
- [Installation d'OpenTofu](#installation-dopentofu)
- [Structure du projet](#structure-du-projet)
- [Ressources créées](#ressources-créées)
- [Utilisation](#utilisation)
- [Accès à Portainer](#accès-à-portainer)
- [Commandes utiles](#commandes-utiles)
- [Fichiers à ne pas commiter](#fichiers-à-ne-pas-commiter)
- [Dépannage](#dépannage)

## Prérequis

- Une distribution basée sur Debian (Debian, Ubuntu, Raspberry Pi OS)
- **Docker installé et démarré** (voir le playbook Ansible du dépôt)
- L'utilisateur courant dans le groupe `docker`, pour qu'OpenTofu puisse accéder à `/var/run/docker.sock` sans `sudo`

Vérifier :

```bash
docker ps
```

Si la commande fonctionne sans `sudo`, tout est prêt.

## Installation d'OpenTofu

```bash
# Télécharger le script d'installation
curl --proto '=https' --tlsv1.2 -fsSL https://get.opentofu.org/install-opentofu.sh -o install-opentofu.sh

# Le rendre exécutable
chmod +x install-opentofu.sh

# Installer OpenTofu en paquet .deb
./install-opentofu.sh --install-method deb

# Supprimer le script
rm install-opentofu.sh
```

Vérifier l'installation :

```bash
tofu version
```

## Structure du projet

```
OpenTofu/
├── main.tf        # Déclaration du provider Docker (kreuzwerker/docker)
├── network.tf     # Réseau Docker "homelab"
├── portainer.tf   # Image, volume, conteneur Portainer et output
└── README.md
```

Le provider `kreuzwerker/docker` se connecte au démon Docker local via `/var/run/docker.sock`.

## Ressources créées

| Ressource | Nom | Description |
|-----------|-----|-------------|
| `docker_network` | `homelab` | Réseau partagé pour les conteneurs du homelab |
| `docker_volume` | `portainer_data` | Stockage persistant des données Portainer |
| `docker_image` | `portainer/portainer-ce:lts` | Image Portainer, version LTS |
| `docker_container` | `portainer` | Conteneur Portainer |

Détails du conteneur Portainer :

| Paramètre | Valeur |
|-----------|--------|
| Port | `9443` (HTTPS) |
| Redémarrage | `unless-stopped` (redémarre au boot, sauf arrêt manuel) |
| Socket Docker | `/var/run/docker.sock` monté pour gérer Docker |
| Données | Volume `portainer_data` monté sur `/data` |
| Réseau | `homelab` |

## Utilisation

### 1. Initialiser

```bash
tofu init
```

Télécharge le provider Docker. À relancer après tout changement dans `main.tf`.

### 2. Prévisualiser

```bash
tofu plan
```

Au premier lancement, le plan doit annoncer **4 ressources à créer** (réseau, volume, image, conteneur).

### 3. Appliquer

```bash
tofu apply
```

Taper `yes` pour confirmer. L'URL de Portainer s'affiche à la fin :

```
Outputs:

portainer_url = "https://localhost:9443"
```

### Supprimer l'infrastructure

```bash
tofu destroy
```

> ⚠️ Supprime le conteneur, le réseau **et le volume `portainer_data`** : la configuration et les comptes Portainer seront perdus.

## Accès à Portainer

1. Ouvrir `https://localhost:9443` (ou `https://<ip-du-serveur>:9443` depuis une autre machine)
2. Accepter l'avertissement du navigateur : Portainer utilise un certificat auto-signé
3. Créer le compte administrateur

> ⏱️ Le compte admin doit être créé **dans les 5 minutes** après le démarrage. Passé ce délai, Portainer se verrouille par sécurité. Dans ce cas :
>
> ```bash
> docker restart portainer
> ```

## Commandes utiles

| Commande | Rôle |
|----------|------|
| `tofu fmt` | Formate automatiquement les fichiers `.tf` |
| `tofu validate` | Vérifie la syntaxe de la configuration |
| `tofu output` | Réaffiche l'URL de Portainer |
| `tofu state list` | Liste les ressources gérées |
| `tofu apply -replace=docker_container.portainer` | Recrée uniquement le conteneur Portainer |
| `docker logs portainer` | Affiche les logs de Portainer |

## Fichiers à ne pas commiter

Ajouter ceci au `.gitignore` :

```gitignore
# Dossier des providers téléchargés
.terraform/

# Fichiers d'état
*.tfstate
*.tfstate.*

# Plans sauvegardés
*.tfplan

# Variables contenant des secrets
*.tfvars

# Logs de crash
crash.log
```

Le fichier `.terraform.lock.hcl` **doit être commité** : il fige la version du provider.

## Dépannage

| Problème | Solution |
|----------|----------|
| `permission denied ... docker.sock` | Ajouter l'utilisateur au groupe `docker`, puis se reconnecter |
| `Cannot connect to the Docker daemon` | Démarrer Docker : `sudo systemctl start docker` |
| `port is already allocated` | Le port 9443 est déjà utilisé : `sudo ss -tlnp \| grep 9443` |
| `Conflict. The container name "/portainer" is already in use` | Un conteneur existe déjà hors OpenTofu : `docker rm -f portainer`, ou l'importer avec `tofu import docker_container.portainer $(docker inspect -f '{{.Id}}' portainer)` |
| Portainer affiche "timed out for security purposes" | `docker restart portainer`, puis créer le compte admin rapidement |