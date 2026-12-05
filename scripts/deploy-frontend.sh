#!/usr/bin/env bash
# Publica el frontend estático en S3 con la URL del API Gateway inyectada.
#
# Uso:
#   ./scripts/deploy-frontend.sh <bucket> <api-base>
# Ejemplo:
#   ./scripts/deploy-frontend.sh recetaya-ep3-frontend-123 http://54.1.2.3:8080/api
set -euo pipefail

BUCKET="${1:?Falta el bucket S3}"
API_BASE="${2:?Falta la URL del API Gateway (termina en /api)}"
AWS="${AWS:-aws}"
AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_PAGER=""

cd "$(dirname "$0")/.."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cp -R frontend/. "$TMP/"
cat > "$TMP/config.js" <<EOF
window.RECETAYA_CONFIG = {
  API_BASE: "${API_BASE}"
};
EOF

echo "==> Subiendo frontend a s3://$BUCKET"
"$AWS" s3 sync "$TMP" "s3://$BUCKET" \
  --delete \
  --cache-control "public, max-age=300" \
  --exclude "config.js" \
  --only-show-errors

# config.js no se cachea fuerte: si cambia la URL del gateway, se ve al instante.
"$AWS" s3 cp "$TMP/config.js" "s3://$BUCKET/config.js" \
  --cache-control "no-cache, no-store, must-revalidate" \
  --content-type "application/javascript" \
  --only-show-errors

"$AWS" s3 website "s3://$BUCKET" \
  --index-document index.html \
  --error-document index.html

echo "Frontend publicado: http://$BUCKET.s3-website-$AWS_REGION.amazonaws.com"
