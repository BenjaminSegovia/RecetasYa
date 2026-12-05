#!/usr/bin/env bash
# Despliega el stack en el manager de Swarm.
#
# Uso:
#   ./swarm/deploy.sh [manager-public-ip] [ruta-ssh-key]
#
# Si no se pasan argumentos, usa MANAGER_HOST y SSH_KEY del entorno.
# El archivo swarm/.env debe existir (copiarlo de swarm/.env.example).
set -euo pipefail

cd "$(dirname "$0")/.."

MANAGER_HOST="${1:-${MANAGER_HOST:?Falta MANAGER_HOST}}"
SSH_KEY="${2:-${SSH_KEY:-$HOME/.ssh/recetaya-ep3.pem}}"
SSH_USER="${SSH_USER:-ec2-user}"
STACK_NAME="${STACK_NAME:-recetaya}"

if [ ! -f swarm/.env ]; then
  echo "Falta swarm/.env. Copia swarm/.env.example y rellena los valores." >&2
  exit 1
fi
if [ ! -f "$SSH_KEY" ]; then
  echo "No existe la llave SSH: $SSH_KEY" >&2
  exit 1
fi
chmod 600 "$SSH_KEY" 2>/dev/null || true

REMOTE_DIR="/home/$SSH_USER/recetaya"
SSH=(ssh -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new)
SCP=(scp -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new)

echo "==> Copiando stack y script de Postgres al manager"
"${SSH[@]}" "$SSH_USER@$MANAGER_HOST" "mkdir -p $REMOTE_DIR/swarm $REMOTE_DIR/infra"
"${SCP[@]}" swarm/docker-stack.yml "$SSH_USER@$MANAGER_HOST:$REMOTE_DIR/swarm/"
"${SCP[@]}" infra/postgres-init.sql "$SSH_USER@$MANAGER_HOST:$REMOTE_DIR/infra/"
"${SCP[@]}" swarm/.env "$SSH_USER@$MANAGER_HOST:$REMOTE_DIR/swarm/.env"

echo "==> Desplegando stack $STACK_NAME"
# Las variables se cargan EN EL MANAGER: `docker stack deploy` interpola el
# compose en la máquina remota, no en la local.
"${SSH[@]}" "$SSH_USER@$MANAGER_HOST" \
  "cd $REMOTE_DIR && set -a && . ./swarm/.env && set +a && docker stack deploy -c swarm/docker-stack.yml --with-registry-auth $STACK_NAME"

echo "==> Servicios"
"${SSH[@]}" "$SSH_USER@$MANAGER_HOST" "docker service ls"

echo
echo "Gateway: http://$MANAGER_HOST:8080/actuator/health"
echo "Mailpit: http://$MANAGER_HOST:8025"
