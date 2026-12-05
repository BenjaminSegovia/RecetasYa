#!/usr/bin/env bash
# Inicializa el manager y une el worker al clúster Swarm.
#
# Uso:
#   ./swarm/bootstrap.sh <manager-public-ip> <worker-public-ip> [ruta-ssh-key]
#
# Requiere las dos EC2 creadas por infra/cloudformation.yaml, con Docker
# instalado por UserData y el puerto 22 abierto desde tu IP.
set -euo pipefail

MANAGER_HOST="${1:?Falta la IP pública del manager}"
WORKER_HOST="${2:?Falta la IP pública del worker}"
SSH_KEY="${3:-$HOME/.ssh/recetaya-ep3.pem}"
SSH_USER="${SSH_USER:-ec2-user}"

if [ ! -f "$SSH_KEY" ]; then
  echo "No existe la llave SSH: $SSH_KEY" >&2
  exit 1
fi
chmod 600 "$SSH_KEY" 2>/dev/null || true

SSH=(ssh -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)
SCP=(scp -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new)

echo "==> Esperando a que el manager tenga Docker listo"
for i in $(seq 1 30); do
  if "${SSH[@]}" "$SSH_USER@$MANAGER_HOST" "docker info >/dev/null 2>&1"; then
    break
  fi
  echo "    intento $i/30..."
  sleep 10
done

MANAGER_PRIVATE="$("${SSH[@]}" "$SSH_USER@$MANAGER_HOST" "hostname -I | awk '{print \$1}'")"
echo "==> Manager privado: $MANAGER_PRIVATE"

echo "==> Inicializando Swarm en el manager (idempotente)"
"${SSH[@]}" "$SSH_USER@$MANAGER_HOST" \
  "docker swarm init --advertise-addr $MANAGER_PRIVATE 2>/dev/null || true"

TOKEN="$("${SSH[@]}" "$SSH_USER@$MANAGER_HOST" "docker swarm join-token -q worker")"
echo "==> Uniendo worker"
"${SSH[@]}" "$SSH_USER@$WORKER_HOST" \
  "docker swarm join --token $TOKEN $MANAGER_PRIVATE:2377 2>/dev/null || true"

echo "==> Nodos del clúster"
"${SSH[@]}" "$SSH_USER@$MANAGER_HOST" "docker node ls"

echo
echo "Listo. Siguiente paso:"
echo "  ./swarm/deploy.sh $MANAGER_HOST $SSH_KEY"
