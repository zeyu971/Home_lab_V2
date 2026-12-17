# Home_lab_V2

Homelab Raspberry Pi décrit en code (Infrastructure as Code) et versionné sur GitHub.

- **Ansible** prépare la machine : mise à jour du système, installation de Docker.
- **OpenTofu** déclare ce qui tourne dessus : réseau Docker, volume et conteneur Portainer.

> **Règle simple :** Ansible s'occupe de *la machine*, OpenTofu s'occupe de *ce qui tourne dessus*.

## Arborescence

```
.
├── Ansible/
│   ├── git.yaml          # Playbook (mise à jour + Docker)
│   ├── inventory.ini     # Machines ciblées
│   └── readme.md
├── OpenTofu/
│   ├── main.tf           # Provider kreuzwerker/docker
│   ├── network.tf        # Réseau Docker "homelab"
│   ├── portainer.tf      # Image, volume, conteneur Portainer, output
│   └── readme.md
├── .gitignore
└── README.md
```

## Répartition des rôles

| Outil | Rôle | Contenu actuel |
|-------|------|----------------|
| **Ansible** | Préparer le Pi | `apt dist-upgrade`, installation de `docker.io`, démarrage du service, ajout de l'utilisateur au groupe `docker` |
| **OpenTofu** | Déclarer les conteneurs | Réseau `homelab`, volume `portainer_data`, conteneur Portainer CE |
| **Docker** | Faire tourner les services | Portainer |
| **GitHub** | Source de vérité | Tout le code ci-dessus |

## Prérequis

- Un Raspberry Pi sous une distribution Debian (Raspberry Pi OS, Debian, Ubuntu)
- Un utilisateur avec les droits `sudo`
- [Ansible](https://docs.ansible.com/) et [OpenTofu](https://opentofu.org/) installés là où tu lances les commandes

Par défaut, les commandes se lancent **directement sur le Pi** (inventaire `localhost`, provider Docker via le socket local). Pour piloter le Pi depuis un autre poste, voir [Exécution à distance](#exécution-à-distance).

## Utilisation

### 1. Préparer le Pi avec Ansible

```bash
cd Ansible
ansible-playbook -i inventory.ini git.yaml -K
```

`-K` demande le mot de passe `sudo`. Une fois le playbook terminé, **déconnecte-toi puis reconnecte-toi** pour que l'appartenance au groupe `docker` soit prise en compte, et vérifie :

```bash
docker ps
```

Détails dans [`Ansible/readme.md`](Ansible/readme.md).

### 2. Déployer les conteneurs avec OpenTofu

```bash
cd OpenTofu
tofu init
tofu plan
tofu apply
```

Détails dans [`OpenTofu/readme.md`](OpenTofu/readme.md).

### 3. Accéder aux services

| Service | URL |
|---------|-----|
| Portainer | `https://<ip-du-pi>:9443` |

Le certificat est auto-signé : accepte l'avertissement du navigateur. Le compte administrateur doit être créé **dans les 5 minutes** après le démarrage ; au-delà, relance le conteneur avec `docker restart portainer`.

## Exécution à distance

Pour lancer Ansible et OpenTofu depuis ton poste plutôt que depuis le Pi :

1. Copie ta clé SSH sur le Pi : `ssh-copy-id pi@<ip-du-pi>`
2. Dans `Ansible/inventory.ini`, utilise :
   ```ini
   [pi]
   raspberrypi ansible_host=<ip-du-pi> ansible_user=pi
   ```
3. Dans `OpenTofu/main.tf`, pointe le provider vers le Pi :
   ```hcl
   provider "docker" {
     host = "ssh://pi@<ip-du-pi>:22"
   }
   ```
   La clé doit être chargée dans l'agent (`ssh-add`) et l'utilisateur doit déjà être dans le groupe `docker` (donc lancer Ansible d'abord).

## Ajouter un service

1. Créer `OpenTofu/<service>.tf` avec une `docker_image` et un `docker_container`
2. `tofu plan` pour vérifier, puis `tofu apply`

## Bonnes pratiques

- Modifier l'infrastructure par le code, pas à la main sur le Pi. Un conteneur créé depuis l'interface Portainer n'est pas connu d'OpenTofu.
- Ne jamais commiter de mot de passe, même en commentaire dans `inventory.ini`. Utiliser une clé SSH, les options `-k` / `-K` ou Ansible Vault.
- Ne pas exposer Portainer sur Internet : il monte `docker.sock` et contrôle donc tout l'hôte. Y accéder via le réseau local ou un VPN.
- Ajouter au `.gitignore` :
  ```gitignore
  .terraform/
  *.tfstate
  *.tfstate.*
  *.tfplan
  *.tfvars
  crash.log
  ```
  Le fichier `.terraform.lock.hcl` **doit** être commité : il fige la version du provider.
