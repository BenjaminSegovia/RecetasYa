#!/usr/bin/env bash
# Borra el stack y vacía los buckets para no dejar costos en el Learner Lab.
# Uso: ./infra/destroy.sh
set -euo pipefail

cd "$(dirname "$0")/.."

export AWS_PAGER=""
export AWS_REGION="${AWS_REGION:-us-east-1}"
STACK_NAME="${STACK_NAME:-recetaya-ep3}"
AWS="${AWS:-aws}"

ACCOUNT_ID="$("$AWS" sts get-caller-identity --query Account --output text)"
ARTIFACTS_BUCKET="${STACK_NAME}-artifacts-${ACCOUNT_ID}-${AWS_REGION}"

echo "==> Vaciando buckets del stack"
for bucket in "$("$AWS" cloudformation describe-stacks --stack-name "$STACK_NAME" \
  --query "Stacks[0].Outputs[?OutputKey=='FrontendBucketName'].OutputValue" --output text 2>/dev/null || true)" \
  "$("$AWS" cloudformation describe-stacks --stack-name "$STACK_NAME" \
  --query "Stacks[0].Outputs[?OutputKey=='ComprobantesBucketName'].OutputValue" --output text 2>/dev/null || true)" \
  "$ARTIFACTS_BUCKET"; do
  if [ -n "$bucket" ] && [ "$bucket" != "None" ]; then
    echo "    $bucket"
    "$AWS" s3 rm "s3://$bucket" --recursive --only-show-errors || true
  fi
done

echo "==> Eliminando stack $STACK_NAME"
"$AWS" cloudformation delete-stack --stack-name "$STACK_NAME" || true
"$AWS" cloudformation wait stack-delete-complete --stack-name "$STACK_NAME" || true

echo "==> Eliminando bucket de artefactos"
"$AWS" s3api delete-bucket --bucket "$ARTIFACTS_BUCKET" 2>/dev/null || true

echo "Listo. Revisa la consola por si quedó alguna EC2 o key pair."
