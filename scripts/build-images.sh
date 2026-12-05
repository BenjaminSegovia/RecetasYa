#!/usr/bin/env bash
# Construye (y opcionalmente publica) las 6 imágenes de los microservicios.
#
# Uso:
#   ./scripts/build-images.sh              # solo build local
#   PUSH=1 ./scripts/build-images.sh       # build + docker push a GHCR
#
# Requiere haber hecho `docker login ghcr.io` para publicar.
set -euo pipefail

cd "$(dirname "$0")/.."

IMAGE_PREFIX="${IMAGE_PREFIX:-ghcr.io/jjesusdev}"
IMAGE_TAG="${IMAGE_TAG:-latest}"
PUSH="${PUSH:-0}"

for servicio in auth-service receta-service inventory-service dispensing-service notification-service api-gateway; do
  imagen="$IMAGE_PREFIX/recetaya-$servicio:$IMAGE_TAG"
  echo "==> $imagen"
  docker build -t "$imagen" "./$servicio"
  if [ "$PUSH" = "1" ]; then
    docker push "$imagen"
  fi
done

echo "Listo. Imágenes: $IMAGE_PREFIX/recetaya-*:$IMAGE_TAG"
