#!/bin/sh -e

HOSTNAME="$1"
[ -n "$HOSTNAME" ] || { echo "usage: $0 hostname"; exit 1; }

# ---------------------------------------------------------------
# Paramètres
# ---------------------------------------------------------------
GIT_REPO="https://github.com/zeyu971/Home_lab_V2.git"
GIT_BRANCH="main"
COMPOSE_SUBDIR="Docker"
RELEASE_REPO="v3.24"   # même branche que l'image Alpine utilisée

# Support de boot : /media/mmcblk0p1 (Raspberry Pi) ou /media/cdrom (ISO x86_64)
BOOT_MEDIA="${BOOT_MEDIA:-/media/mmcblk0p1}"

# Disque persistant pour Docker, par label (mkfs.ext4 -L docker /dev/sdX2)
# Laisser vide pour tout garder en RAM
DOCKER_LABEL="docker"

# Où conserver les clés SSH de l'hôte (doit survivre au reboot)
# Sur Pi : la carte SD. Sur ISO x86 (lecture seule) : mettre un chemin sur un disque persistant.
# Laisser vide pour régénérer les clés à chaque boot.
HOSTKEYS_DIR="${HOSTKEYS_DIR-$BOOT_MEDIA/ssh-hostkeys}"

# Clé publique SSH pour root (laisser vide pour ne pas l'ajouter)
SSH_KEY="ssh-ed25519 AAAA... ton@pc"

# Politique de mise à jour des images : missing (versions épinglées dans les compose) ou always
PULL_POLICY="missing"

# Racine du dépôt (à exporter quand le script est lancé par mkimage)
REPO_DIR="${REPO_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -f "$REPO_DIR/requirements.txt" ] || {
	echo "requirements.txt introuvable dans $REPO_DIR (exporte REPO_DIR)"; exit 1; }

# ---------------------------------------------------------------
cleanup() { rm -rf "$tmp"; }
makefile() {
	OWNER="$1"; PERMS="$2"; FILENAME="$3"
	cat > "$FILENAME"
	chown "$OWNER" "$FILENAME"
	chmod "$PERMS" "$FILENAME"
}
rc_add() {
	mkdir -p "$tmp"/etc/runlevels/"$2"
	ln -sf /etc/init.d/"$1" "$tmp"/etc/runlevels/"$2"/"$1"
}

tmp="$(mktemp -d)"
trap cleanup EXIT

# ---------------------------------------------------------------
# Nom d'hôte
# ---------------------------------------------------------------
mkdir -p "$tmp"/etc
makefile root:root 0644 "$tmp"/etc/hostname <<EOF
$HOSTNAME
EOF

makefile root:root 0644 "$tmp"/etc/hosts <<EOF
127.0.0.1	$HOSTNAME localhost
::1		$HOSTNAME localhost
EOF

# ---------------------------------------------------------------
# Réseau en DHCP
# ---------------------------------------------------------------
mkdir -p "$tmp"/etc/network
makefile root:root 0644 "$tmp"/etc/network/interfaces <<EOF
auto lo
iface lo inet loopback

auto eth0
iface eth0 inet dhcp
EOF

# ---------------------------------------------------------------
# Paquets : base indispensable + requirements.txt du dépôt
# ---------------------------------------------------------------
mkdir -p "$tmp"/etc/apk
{
	printf '%s\n' alpine-base kbd-bkeymaps openssh chrony curl git docker docker-cli-compose
	tr -s ' \t' '\n\n' < "$REPO_DIR/requirements.txt"
} | grep -v '^$' | sort -u > "$tmp"/etc/apk/world
chmod 0644 "$tmp"/etc/apk/world

makefile root:root 0644 "$tmp"/etc/apk/repositories <<EOF
$BOOT_MEDIA/apks
https://dl-cdn.alpinelinux.org/alpine/$RELEASE_REPO/main
https://dl-cdn.alpinelinux.org/alpine/$RELEASE_REPO/community
EOF

# ---------------------------------------------------------------
# Clavier français
# ---------------------------------------------------------------
mkdir -p "$tmp"/etc/conf.d
makefile root:root 0644 "$tmp"/etc/conf.d/loadkmap <<EOF
KEYMAP=/usr/share/bkeymaps/fr/fr-azerty.bmap.gz
EOF

# ---------------------------------------------------------------
# Stockage persistant pour Docker (nofail : le boot continue sans le disque)
# ---------------------------------------------------------------
if [ -n "$DOCKER_LABEL" ]; then
	mkdir -p "$tmp"/var/lib/docker
	makefile root:root 0644 "$tmp"/etc/fstab <<EOF
LABEL=$DOCKER_LABEL	/var/lib/docker	ext4	defaults,noatime,nofail	0 2
EOF
fi

# ---------------------------------------------------------------
# Accès SSH par clé
# ---------------------------------------------------------------
if [ -n "$SSH_KEY" ]; then
	mkdir -p "$tmp"/root/.ssh
	chmod 700 "$tmp"/root/.ssh
	makefile root:root 0600 "$tmp"/root/.ssh/authorized_keys <<EOF
$SSH_KEY
EOF
fi

# ---------------------------------------------------------------
# Clés SSH de l'hôte : restaurées avant sshd, créées et sauvegardées au 1er boot
# ---------------------------------------------------------------
mkdir -p "$tmp"/etc/init.d
if [ -n "$HOSTKEYS_DIR" ]; then
	makefile root:root 0644 "$tmp"/etc/conf.d/ssh-hostkeys <<EOF
HOSTKEYS_DIR="$HOSTKEYS_DIR"
BOOT_MEDIA="$BOOT_MEDIA"
EOF

	makefile root:root 0755 "$tmp"/etc/init.d/ssh-hostkeys <<'EOF'
#!/sbin/openrc-run
description="Restaure les clés SSH de l'hôte depuis un stockage persistant"

depend() {
	need localmount
	before sshd
}

start() {
	ebegin "Clés SSH de l'hôte"
	if ls "$HOSTKEYS_DIR"/ssh_host_*_key >/dev/null 2>&1; then
		cp "$HOSTKEYS_DIR"/ssh_host_* /etc/ssh/
	else
		ssh-keygen -A
		# Le support de boot est en lecture seule : on le passe en écriture le temps de la copie
		mount -o remount,rw "$BOOT_MEDIA" 2>/dev/null || true
		mkdir -p "$HOSTKEYS_DIR" && cp /etc/ssh/ssh_host_* "$HOSTKEYS_DIR"/
		mount -o remount,ro "$BOOT_MEDIA" 2>/dev/null || true
	fi
	chmod 600 /etc/ssh/ssh_host_*_key
	chmod 644 /etc/ssh/ssh_host_*_key.pub
	eend 0
}
EOF
fi

# ---------------------------------------------------------------
# Configuration git + compose
# ---------------------------------------------------------------
makefile root:root 0644 "$tmp"/etc/conf.d/git-compose <<EOF
GIT_REPO="$GIT_REPO"
GIT_BRANCH="$GIT_BRANCH"
GIT_DIR="/var/lib/homelab"
COMPOSE_SUBDIR="$COMPOSE_SUBDIR"
PULL_POLICY="$PULL_POLICY"
EOF

# ---------------------------------------------------------------
# Script : clone/pull du dépôt, lance les stacks, supprime celles retirées
# Usage : git-compose-sync [--force]
# ---------------------------------------------------------------
mkdir -p "$tmp"/usr/local/bin
makefile root:root 0755 "$tmp"/usr/local/bin/git-compose-sync <<'EOF'
#!/bin/sh
. /etc/conf.d/git-compose
LOG=/var/log/git-compose.log

# Empêche deux exécutions simultanées (boot + cron)
exec 9>/run/git-compose.lock
flock -n 9 || exit 0

# Limite la taille du log (il vit en RAM)
if [ -f "$LOG" ]; then
  tail -n 1000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi
exec >>"$LOG" 2>&1

echo "=== $(date '+%F %T') ==="
CHANGED=0

if [ -d "$GIT_DIR/.git" ]; then
  OLD=$(git -C "$GIT_DIR" rev-parse HEAD)
  git -C "$GIT_DIR" pull --ff-only origin "$GIT_BRANCH" || { echo "échec du pull"; exit 1; }
  NEW=$(git -C "$GIT_DIR" rev-parse HEAD)
  [ "$OLD" != "$NEW" ] && CHANGED=1
else
  git clone --branch "$GIT_BRANCH" "$GIT_REPO" "$GIT_DIR" || { echo "échec du clone"; exit 1; }
  CHANGED=1
fi

if [ "$CHANGED" = 0 ] && [ "$1" != "--force" ]; then
  echo "aucun changement"
  exit 0
fi

if [ ! -d "$GIT_DIR/$COMPOSE_SUBDIR" ]; then
  echo "dossier $GIT_DIR/$COMPOSE_SUBDIR introuvable"
  exit 1
fi

# Attend que le démon docker soit prêt
for i in $(seq 1 30); do
  docker info >/dev/null 2>&1 && break
  sleep 2
done

# Lance chaque stack trouvée et note son nom
EXPECTED=/run/git-compose.expected
: > "$EXPECTED"

find "$GIT_DIR/$COMPOSE_SUBDIR" -maxdepth 2 \
  \( -name 'compose.yml' -o -name 'compose.yaml' \
     -o -name 'docker-compose.yml' -o -name 'docker-compose.yaml' \) |
while read -r f; do
  dir=$(dirname "$f")
  project=$(basename "$dir" | tr '[:upper:]' '[:lower:]')
  echo "$project" >> "$EXPECTED"
  echo "--> $project ($f)"
  docker compose -p "$project" -f "$f" --project-directory "$dir" \
    up -d --pull "$PULL_POLICY" --remove-orphans
done

# Supprime les stacks qui ne sont plus dans le dépôt
# (garde-fou : si aucune stack n'a été trouvée, on ne supprime rien)
if [ -s "$EXPECTED" ]; then
  docker ps -a --filter label=com.docker.compose.project \
    --format '{{.Label "com.docker.compose.project"}}' | sort -u |
  while read -r p; do
    grep -qx "$p" "$EXPECTED" || {
      echo "--> suppression de $p (retiré du dépôt)"
      docker compose -p "$p" down --remove-orphans
    }
  done
fi
EOF

# ---------------------------------------------------------------
# Au boot : attend le réseau puis clone + lance tout (en arrière-plan)
# ---------------------------------------------------------------
mkdir -p "$tmp"/etc/local.d
makefile root:root 0755 "$tmp"/etc/local.d/git-compose.start <<'EOF'
#!/bin/sh
(
  for i in $(seq 1 60); do
    ping -c1 -W2 github.com >/dev/null 2>&1 && break
    sleep 5
  done
  /usr/local/bin/git-compose-sync --force
) &
EOF

# ---------------------------------------------------------------
# Toutes les 15 min : git pull, relance seulement si changement
# ---------------------------------------------------------------
mkdir -p "$tmp"/etc/periodic/15min
makefile root:root 0755 "$tmp"/etc/periodic/15min/git-compose <<'EOF'
#!/bin/sh
/usr/local/bin/git-compose-sync
EOF

# ---------------------------------------------------------------
# Services système
# ---------------------------------------------------------------
rc_add devfs sysinit
rc_add dmesg sysinit
rc_add mdev sysinit
rc_add hwdrivers sysinit
rc_add modloop sysinit

# Le Pi n'a pas d'horloge matérielle
case "$BOOT_MEDIA" in
	/media/mmcblk*) rc_add swclock boot ;;
	*)              rc_add hwclock boot ;;
esac
rc_add modules boot
rc_add sysctl boot
rc_add hostname boot
rc_add bootmisc boot
rc_add syslog boot
rc_add networking boot
rc_add loadkmap boot
rc_add localmount boot
[ -n "$HOSTKEYS_DIR" ] && rc_add ssh-hostkeys boot

rc_add cgroups default
rc_add chronyd default
rc_add sshd default
rc_add crond default
rc_add docker default
rc_add local default

rc_add mount-ro shutdown
rc_add killprocs shutdown
rc_add savecache shutdown

# ---------------------------------------------------------------
# Archive de l'overlay
# ---------------------------------------------------------------
DIRS="etc usr"
[ -d "$tmp"/root ] && DIRS="$DIRS root"
[ -d "$tmp"/var ] && DIRS="$DIRS var"
tar -c -C "$tmp" $DIRS | gzip -9n > "$HOSTNAME".apkovl.tar.gz
echo "Overlay créé : $HOSTNAME.apkovl.tar.gz"