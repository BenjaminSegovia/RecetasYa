#!/usr/bin/env bash
# Demuestra el escalado horizontal de un servicio sin downtime.
#
# Uso:
#   ./swarm/scale.sh [replicas] [servicio]
#   ./swarm/scale.sh 3 receta-service
#   ./swarm/scale.sh 1 receta-service
set -euo pipefail

REPLICAS="${1:-3}"
SERVICIO="${2:-receta-service}"
STACK_NAME="${STACK_NAME:-recetaya}"
MANAGER_HOST="${MANAGER_HOST:?Falta MANAGER_HOST}"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/recetaya-ep3.pem}"
SSH_USER="${SSH_USER:-ec2-user}"

ssh -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new "$SSH_USER@$MANAGER_HOST" \
  "docker service scale ${STACK_NAME}_${SERVICIO}=${REPLICAS} && docker service ps ${STACK_NAME}_${SERVICIO}"
