# Ansible – Homelab Raspberry Pi

Playbook Ansible pour préparer un Raspberry Pi : mise à jour du système et installation de Docker.

## Structure

```
Ansible/
├── inventory.ini   # Liste des machines ciblées
├── git.yaml        # Playbook
└── README.md
```

## Ce que fait le playbook

| Étape | Description |
|-------|-------------|
| Hello World | Test de connexion avec un `echo` |
| Upgrade | Mise à jour complète du système (`apt dist-upgrade`) |
| Docker | Installation de `docker.io` et `docker-compose` |
| Service | Démarrage de Docker et activation au boot |
| Groupe | Ajout de l'utilisateur au groupe `docker` (utilisation sans `sudo`) |

## Prérequis

Sur la machine qui lance Ansible :

```bash
pip install ansible
sudo apt install sshpass   # nécessaire pour la connexion par mot de passe
```

Sur le Raspberry Pi :
- SSH activé
- Un utilisateur avec les droits `sudo`

## Configuration de l'inventory

### Mode test (local)

```ini
[pi]
localhost ansible_connection=local
```

### Mode Raspberry Pi (SSH)

Toutes les variables doivent être **sur la même ligne** que l'hôte :

```ini
[pi]
raspberrypi ansible_host=192.168.1.50 ansible_user=pi
```

Se connecter une première fois à la main pour accepter l'empreinte SSH :

```bash
ssh pi@192.168.1.50
```

## Utilisation

Tester la connexion :

```bash
ansible -i inventory.ini pi -m ping -k
```

Lancer le playbook :

```bash
ansible-playbook -i inventory.ini git.yaml -k -K
```

| Option | Rôle |
|--------|------|
| `-i inventory.ini` | Fichier d'inventory à utiliser |
| `-k` | Demande le mot de passe SSH |
| `-K` | Demande le mot de passe `sudo` |
| `-v` | Mode verbeux (`-vvv` pour plus de détails) |

Après l'ajout au groupe `docker`, se déconnecter puis se reconnecter au Pi pour que le changement prenne effet.

## Sécurité

Ne **jamais** commiter de mot de passe en clair dans `inventory.ini`. Préférer :
- les options `-k` / `-K` au lancement
- une clé SSH (`ssh-keygen -t ed25519` puis `ssh-copy-id pi@<ip>`)
- Ansible Vault pour chiffrer les secrets

## Vérification

Sur le Pi, après exécution :

```bash
docker --version
docker run hello-world
```