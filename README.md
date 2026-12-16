# Homelab Raspberry Pi — Infrastructure as Code

Configuration complète d'un Raspberry Pi, de l'OS jusqu'aux services, entièrement décrite en code et versionnée sur GitHub.

- **Ansible** : configuration du Linux (le Pi lui-même)
- **OpenTofu** : lancement et gestion des conteneurs Docker

## Répartition des rôles

| Outil | Rôle | Exemples |
|-------|------|----------|
| **Ansible** | Préparer le Pi (la machine) | MAJ système, utilisateur, SSH, installation de Docker, swap/zram, firewall |
| **OpenTofu** | Déclarer les conteneurs (l'état voulu) | Images, conteneurs, réseaux, volumes via le provider `kreuzwerker/docker` |
| **Docker** | Faire tourner les services | Portainer, etc. |
| **GitHub** | Source de vérité | Code + éventuellement CI (lint, `tofu plan`) |

> **Règle simple :** Ansible s'occupe de *la machine*, OpenTofu s'occupe de *ce qui tourne dessus*.

## Arborescence

```
.
├── Ansible/              # Configuration du Linux (playbooks, rôles, inventaire)
├── OpenTofu/             # Déclaration des conteneurs
│   ├── main.tf           # Provider kreuzwerker/docker
│   ├── networks.tf       # Réseaux Docker
│   ├── volumes.tf        # Volumes persistants
│   ├── variables.tf      # Variables (hôte, ports, etc.)
│   └── <service>.tf      # Un fichier par service (portainer.tf, ...)
├── .gitignore
└── README.md
```

## Prérequis

- Un Raspberry Pi avec un accès SSH
- Sur le poste de travail :
  - [Ansible](https://docs.ansible.com/)
  - [OpenTofu](https://opentofu.org/)
  - Une clé SSH autorisée sur le Pi

## Utilisation

### 1. Configurer le Pi avec Ansible

```bash
cd Ansible
ansible-playbook -i inventory.ini playbook.yml
```

À la fin, le Pi est à jour, sécurisé, et Docker est installé.

### 2. Déployer les conteneurs avec OpenTofu

Le provider Docker se connecte au démon du Pi via SSH :

```hcl
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {
  host = "ssh://pi@<ip-du-pi>:22"
}
```

Puis :

```bash
cd OpenTofu
tofu init
tofu plan
tofu apply
```

### 3. Accéder aux services

| Service | URL |
|---------|-----|
| Portainer | `https://<ip-du-pi>:9443` |

## Ajouter un service

1. Créer un fichier `OpenTofu/<service>.tf`
2. Déclarer l'image (`docker_image`) et le conteneur (`docker_container`)
3. `tofu plan` pour vérifier, puis `tofu apply`

## Workflow

1. Modifier le code (dans `Ansible/` ou `OpenTofu/`)
2. Ouvrir une Pull Request → la CI lance le lint et `tofu plan`
3. Relire le plan, merger
4. Appliquer (`ansible-playbook` ou `tofu apply`)

Le dépôt GitHub reste la **source de vérité** : aucune modification manuelle sur le Pi.

## CI (optionnelle)

- `ansible-lint` sur `Ansible/`
- `tofu fmt -check` et `tofu validate` sur `OpenTofu/`
- `tofu plan` (nécessite un accès au Pi depuis le runner, par exemple via Tailscale ou un runner auto-hébergé)

## Notes

- Le fichier d'état OpenTofu (`terraform.tfstate`) et le dossier `.terraform/` ne doivent **pas** être commités : les ajouter au `.gitignore`.
- Les secrets (mots de passe, tokens) se gèrent avec Ansible Vault ou des variables d'environnement, jamais en clair dans le dépôt.# Home_lab_V2

# Homelab Raspberry Pi — Infrastructure as Code

Configuration complète d'un Raspberry Pi, de l'OS jusqu'aux services, entièrement décrite en code et versionnée sur GitHub.

- **Ansible** : configuration du Linux (le Pi lui-même)
- **OpenTofu** : lancement et gestion des conteneurs Docker

## Répartition des rôles

| Outil | Rôle | Exemples |
|-------|------|----------|
| **Ansible** | Préparer le Pi (la machine) | MAJ système, utilisateur, SSH, installation de Docker, swap/zram, firewall |
| **OpenTofu** | Déclarer les conteneurs (l'état voulu) | Images, conteneurs, réseaux, volumes via le provider `kreuzwerker/docker` |
| **Docker** | Faire tourner les services | Portainer, etc. |
| **GitHub** | Source de vérité | Code + éventuellement CI (lint, `tofu plan`) |

> **Règle simple :** Ansible s'occupe de *la machine*, OpenTofu s'occupe de *ce qui tourne dessus*.

## Arborescence

```
.
├── ansible/
│   ├── inventory.ini          # Adresse du Pi
│   ├── playbook.yml           # Playbook principal
│   └── roles/
│       ├── base/              # MAJ système, paquets, utilisateur
│       ├── ssh/               # Durcissement SSH
│       ├── docker/            # Installation de Docker
│       ├── zram/              # Swap / zram
│       └── firewall/          # Règles UFW
├── tofu/
│   ├── main.tf                # Provider kreuzwerker/docker
│   ├── networks.tf            # Réseaux Docker
│   ├── volumes.tf             # Volumes persistants
│   ├── containers.tf          # Conteneurs (Portainer, etc.)
│   └── variables.tf
├── .github/
│   └── workflows/
│       └── ci.yml             # Lint + tofu plan
└── README.md
```

## Prérequis

- Un Raspberry Pi avec Raspberry Pi OS (64 bits recommandé) et un accès SSH
- Sur le poste de travail :
  - [Ansible](https://docs.ansible.com/)
  - [OpenTofu](https://opentofu.org/)
  - Une clé SSH autorisée sur le Pi

## Utilisation

### 1. Configurer le Pi avec Ansible

Renseigner l'adresse du Pi dans `ansible/inventory.ini` :

```ini
[pi]
raspberrypi.local ansible_user=pi
```

Lancer le playbook :

```bash
cd ansible
ansible-playbook -i inventory.ini playbook.yml
```

À la fin, le Pi est à jour, sécurisé, et Docker est installé.

### 2. Déployer les conteneurs avec OpenTofu

Le provider Docker se connecte au démon du Pi via SSH :

```hcl
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {
  host = "ssh://pi@raspberrypi.local:22"
}
```

Puis :

```bash
cd tofu
tofu init
tofu plan
tofu apply
```

### 3. Accéder aux services

| Service | URL |
|---------|-----|
| Portainer | `https://raspberrypi.local:9443` |

## Workflow

1. Modifier le code (rôle Ansible ou fichier `.tf`)
2. Ouvrir une Pull Request → la CI lance le lint et `tofu plan`
3. Relire le plan, merger
4. Appliquer (`ansible-playbook` ou `tofu apply`)

Le dépôt GitHub reste la **source de vérité** : aucune modification manuelle sur le Pi.

## CI (optionnelle)

La CI GitHub Actions peut exécuter :
- `ansible-lint` sur le dossier `ansible/`
- `tofu fmt -check` et `tofu validate` sur le dossier `tofu/`
- `tofu plan` (nécessite un accès au Pi depuis le runner, par exemple via un runner auto-hébergé ou Tailscale)

## Notes

- Le fichier d'état OpenTofu (`terraform.tfstate`) ne doit **pas** être commité : l'ajouter au `.gitignore` ou utiliser un backend distant.
- Les secrets (mots de passe, tokens) se gèrent avec Ansible Vault ou des variables d'environnement, jamais en clair dans le dépôt.
