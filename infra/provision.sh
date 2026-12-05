#!/usr/bin/env bash
# Provisiona toda la infraestructura de la EP3 en AWS Academy Learner Lab.
#
# Uso:
#   ./infra/provision.sh
#
# Requisitos:
#   - AWS CLI v2 configurado con las credenciales del Learner Lab
#     (AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY y AWS_SESSION_TOKEN).
#   - Docker o Maven disponibles para compilar la Lambda.
#   - La región debe ser us-east-1 (o exportar AWS_REGION).
#
# El script es idempotente: si el stack ya existe, actualiza lo que cambió.
set -euo pipefail

cd "$(dirname "$0")/.."

export AWS_PAGER=""
export AWS_REGION="${AWS_REGION:-us-east-1}"
STACK_NAME="${STACK_NAME:-recetaya-ep3}"
PROJECT_NAME="${PROJECT_NAME:-recetaya-ep3}"
KEY_NAME="${KEY_NAME:-recetaya-ep3}"
INSTANCE_TYPE="${INSTANCE_TYPE:-t3.medium}"
SSH_CIDR="${SSH_CIDR:-0.0.0.0/0}"
AWS="${AWS:-aws}"

echo "==> Verificando credenciales AWS"
ACCOUNT_ID="$("$AWS" sts get-caller-identity --query Account --output text)"
echo "    Cuenta: $ACCOUNT_ID | Región: $AWS_REGION"

ARTIFACTS_BUCKET="${PROJECT_NAME}-artifacts-${ACCOUNT_ID}-${AWS_REGION}"

echo "==> Key pair $KEY_NAME"
if ! "$AWS" ec2 describe-key-pairs --key-names "$KEY_NAME" >/dev/null 2>&1; then
  mkdir -p "$HOME/.ssh"
  "$AWS" ec2 create-key-pair \
    --key-name "$KEY_NAME" \
    --query KeyMaterial --output text > "$HOME/.ssh/$KEY_NAME.pem"
  chmod 600 "$HOME/.ssh/$KEY_NAME.pem"
  echo "    Creado: ~/.ssh/$KEY_NAME.pem"
else
  echo "    Ya existe (se reutiliza)"
fi

echo "==> Bucket de artefactos: $ARTIFACTS_BUCKET"
if ! "$AWS" s3api head-bucket --bucket "$ARTIFACTS_BUCKET" >/dev/null 2>&1; then
  if [ "$AWS_REGION" = "us-east-1" ]; then
    "$AWS" s3api create-bucket --bucket "$ARTIFACTS_BUCKET" >/dev/null
  else
    "$AWS" s3api create-bucket --bucket "$ARTIFACTS_BUCKET" \
      --create-bucket-configuration "LocationConstraint=$AWS_REGION" >/dev/null
  fi
  "$AWS" s3api put-public-access-block --bucket "$ARTIFACTS_BUCKET" \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
fi

echo "==> Compilando la Lambda (Java 21)"
(
  cd lambda-comprobante
  if command -v mvn >/dev/null 2>&1; then
    mvn -B -q -DskipTests package
  else
    docker run --rm \
      -v "$PWD":/app -w /app \
      maven:3.9-eclipse-temurin-21 \
      mvn -B -q -DskipTests package
  fi
)
JAR="lambda-comprobante/target/lambda-comprobante.jar"
test -f "$JAR" || { echo "No se generó $JAR" >&2; exit 1; }

echo "==> Subiendo JAR a S3"
"$AWS" s3 cp "$JAR" "s3://$ARTIFACTS_BUCKET/lambda/comprobante.jar" --only-show-errors

echo "==> Desplegando CloudFormation"
"$AWS" cloudformation deploy \
  --stack-name "$STACK_NAME" \
  --template-file infra/cloudformation.yaml \
  --capabilities CAPABILITY_IAM \
  --no-fail-on-empty-changeset \
  --parameter-overrides \
    "ProjectName=$PROJECT_NAME" \
    "KeyName=$KEY_NAME" \
    "InstanceType=$INSTANCE_TYPE" \
    "SshCidr=$SSH_CIDR" \
    "LambdaCodeBucket=$ARTIFACTS_BUCKET" \
    "LambdaCodeKey=lambda/comprobante.jar"

echo "==> Outputs"
"$AWS" cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --query "Stacks[0].Outputs" --output json > infra/stack-outputs.json

"$AWS" cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --query "Stacks[0].Outputs[].[OutputKey,OutputValue]" --output table

echo
echo "Stack listo: $STACK_NAME"
echo "Outputs guardados en infra/stack-outputs.json"
echo
echo "Siguiente paso:"
echo "  1. ./swarm/bootstrap.sh <IP-manager> <IP-worker> ~/.ssh/$KEY_NAME.pem"
echo "  2. Copiar swarm/.env.example a swarm/.env y completar secretos"
echo "  3. ./swarm/deploy.sh <IP-manager> ~/.ssh/$KEY_NAME.pem"
