# RecetaYA — EP3: Docker, Swarm, CI/CD, AWS y Serverless

> Evaluación Parcial N°3 de **JVY0101 — Java: Diseño y Construcción de Soluciones Nativas en Nube**.
>
> La aplicación ya existía (microservicios Spring Boot + PostgreSQL + SQS local).
> En esta entrega se agrega **todo lo que faltaba para desplegarla en la nube**:
> imágenes de producción, Docker Swarm de 2 nodos, CI/CD con GitHub Actions,
> infraestructura como código con CloudFormation, colas SQS reales y una
> **función Lambda** que genera comprobantes PDF en S3.

---

## 1. Arquitectura

```
                              Internet
                                 │
              ┌──────────────────┴──────────────────┐
              │                                     │
   Frontend estático S3                    http://<manager>:8080
   (HTML/CSS/JS + config.js)                         │
                                          Spring Cloud Gateway
                                          (único puerto público)
                                                     │
        ┌───────────────┬───────────────┬────────────┼────────────┐
        │               │               │            │            │
  auth-service   receta-service   inventory-service  dispensing  notification
        │               │               │            │            │
    auth_db         receta_db      inventory_db   dispensing_db   (worker)
                        │               │            │
                        └──SQS reserva──┘            └──SQS dispensación──► Lambda
                                        │                                    │
                                        └──SQS notificación──► notification  └──► S3 PDF
                                                                             └──► CloudWatch
```

**Infraestructura AWS (CloudFormation):**

| Recurso | Uso |
|---|---|
| VPC + 2 subredes públicas | Red aislada de la demo |
| 2 × EC2 `t3.medium` | Docker Swarm: 1 manager + 1 worker |
| Security Group | 8080 público; 22/8025 restringidos; puertos Swarm solo en la VPC |
| 3 colas SQS + 3 DLQ | reserva de stock, notificaciones y dispensaciones |
| 2 buckets S3 | frontend estático y comprobantes PDF privados |
| Lambda Java 21 | consume `dispensacion-queue`, genera PDF y lo guarda en S3 |
| CloudWatch Logs | logs de la Lambda y de los servicios |
| GHCR | registro de imágenes (Learner Lab no ofrece ECR) |

**Decisiones técnicas (IE9):**

- **2 nodos y no 1:** demuestra manager/worker real, tolerancia a fallos y
  programación de réplicas. `t3.medium` es el mínimo razonable para 7 servicios.
- **Postgres en Swarm y no RDS:** Learner Lab no garantiza RDS y el costo/tiempo
  de la demo no lo justifica. En producción se reemplaza por RDS Multi-AZ; el
  cambio es solo la URL JDBC. El contenedor está fijado al manager y tiene un
  volumen persistente.
- **Un Postgres con 4 bases lógicas:** aísla datos por servicio sin pagar 4
  contenedores. Es una decisión de demo, documentada como tal.
- **GHCR y no ECR:** Learner Lab no permite crear repositorios ECR. GHCR es
  gratis, se integra con GitHub Actions y las imágenes pueden ser públicas.
- **CloudFormation y no Terraform:** no requiere instalar nada extra, el estado
  lo maneja AWS y se ve en la consola, que es lo que pide la evaluación.
- **Lambda Java 21 y no Python:** mantiene el mismo lenguaje del proyecto y
  demuestra una función serverless real con SDK AWS.
- **API Gateway Spring Cloud Gateway:** ya existía, centraliza rutas, CORS y JWT.
  Solo el 8080 queda público; los microservicios no exponen puertos al host.
- **Healthchecks + `update_config: start-first`:** Swarm no manda tráfico a una
  réplica nueva hasta que el healthcheck pasa, y mantiene la vieja hasta entonces.
- **DLQ con `maxReceiveCount: 3`:** un mensaje venenoso no bloquea la cola; se
  puede inspeccionar y reintentar.

---

## 2. Requisitos

- Docker Desktop con Docker Compose v2 (probado con Docker 29).
- Java 21 y Maven 3.9 (para compilar/tests; la Lambda también se puede compilar
  con Docker).
- AWS CLI v2 y credenciales de **AWS Academy Learner Lab**.
- Cuenta de GitHub con permisos sobre el repo/fork.
- LocalStack 2.3.2 (community, sin token) para el SQS local; lo levanta el compose.

---

## 3. Levantar en local

```bash
cp .env.example .env
# Editar .env: POSTGRES_PASSWORD, JWT_SECRET (32+ caracteres),
# INTERNAL_API_KEY y SEED_PASSWORD.

# Opción A (recomendada en PC con poca RAM): usar las imágenes ya construidas
# por GitHub Actions. No compila nada localmente.
docker compose pull
docker compose up -d --no-build

# Opción B: compilar localmente. En un PC de 8 GB hacerlo de a uno para no
# agotar la memoria (cada build de Maven usa ~1 GB).
COMPOSE_PARALLEL_LIMIT=1 docker compose build
docker compose up -d
docker compose ps
```

> Si los packages de GHCR están privados: `docker login ghcr.io` antes del
> `pull`, o pide a Benja que los ponga públicos (Settings → Packages).

Servicios:

| URL | Qué es |
|---|---|
| http://localhost:5501 | Frontend (Nginx) |
| http://localhost:8080/actuator/health | API Gateway |
| http://localhost:8025 | Mailpit (correos de notificación) |
| http://localhost:4566 | LocalStack (SQS) |

Credenciales seed: `medico1` / `farma1`, contraseña = `SEED_PASSWORD`.

Prueba rápida:

```bash
curl http://localhost:8080/actuator/health
python3 scripts/e2e.py http://localhost:8080/api
```

Detener:

```bash
docker compose down          # conserva datos
docker compose down -v       # borra bases y colas locales
```

### Tests

```bash
export JAVA_HOME=/ruta/a/jdk-21
export PATH="$JAVA_HOME/bin:$PATH"

for s in auth-service receta-service inventory-service dispensing-service notification-service api-gateway; do
  mvn -B -f "$s/pom.xml" -Dtest='*Test' -DfailIfNoTests=false test
done

mvn -B -f lambda-comprobante/pom.xml test package
```

---

## 4. Provisionar AWS (Learner Lab)

1. Entrar a **AWS Academy → Learner Lab → Start Lab**.
2. Abrir **AWS Details → AWS CLI** y copiar el bloque `[default]` a
   `~/.aws/credentials` (incluye `aws_session_token`), o exportar:
   ```bash
   export AWS_ACCESS_KEY_ID=...
   export AWS_SECRET_ACCESS_KEY=...
   export AWS_SESSION_TOKEN=...
   export AWS_REGION=us-east-1
   ```
3. Verificar:
   ```bash
   aws sts get-caller-identity
   ```
4. Ejecutar:
   ```bash
   chmod +x infra/provision.sh
   ./infra/provision.sh
   ```

El script:

- crea el key pair `recetaya-ep3` en `~/.ssh/recetaya-ep3.pem` si no existe;
- compila `lambda-comprobante` (con Maven o Docker);
- crea el bucket de artefactos y sube el JAR;
- despliega `infra/cloudformation.yaml`;
- imprime los outputs y los guarda en `infra/stack-outputs.json`.

> **Learner Lab:** el stack usa `LabRole` para Lambda y `LabInstanceProfile`
> para EC2, porque el lab no permite crear roles IAM. Las credenciales expiran
> cada pocas horas: renovarlas antes de provisionar o grabar.

Outputs importantes: `ManagerPublicIp`, `GatewayUrl`, `FrontendUrl`,
`ComprobantesBucketName`, `DispensacionQueueUrl`.

### Destruir todo

```bash
./infra/destroy.sh
```

Esto vacía los buckets, borra el stack y el bucket de artefactos. Revisar la
consola por si queda alguna EC2 o key pair.

---

## 5. Docker Swarm

Con las dos EC2 creadas:

```bash
chmod 600 ~/.ssh/recetaya-ep3.pem

# 1) Inicializa el manager y une el worker (idempotente)
./swarm/bootstrap.sh <IP-manager> <IP-worker> ~/.ssh/recetaya-ep3.pem

# 2) Configura secretos del stack
cp swarm/.env.example swarm/.env
nano swarm/.env
#    IMAGE_PREFIX=ghcr.io/<tu-usuario>
#    IMAGE_TAG=latest (o el SHA del commit)
#    POSTGRES_PASSWORD, JWT_SECRET, INTERNAL_API_KEY, SEED_PASSWORD
#    FRONTEND_ORIGINS=http://<bucket>.s3-website-us-east-1.amazonaws.com

# 3) Despliega
./swarm/deploy.sh <IP-manager> ~/.ssh/recetaya-ep3.pem
```

Verificar:

```bash
ssh -i ~/.ssh/recetaya-ep3.pem ec2-user@<IP-manager>
docker node ls
docker service ls
docker service ps recetaya_receta-service
curl http://<IP-manager>:8080/actuator/health
```

Escalar sin downtime:

```bash
MANAGER_HOST=<IP-manager> ./swarm/scale.sh 3 receta-service
MANAGER_HOST=<IP-manager> ./swarm/scale.sh 1 receta-service
```

> Si las imágenes de GHCR son privadas, hacer `docker login ghcr.io` en el
> manager antes de desplegar (o poner los packages públicos).

### Imágenes manuales (si no se usa el pipeline)

```bash
docker login ghcr.io
IMAGE_PREFIX=ghcr.io/<tu-usuario> PUSH=1 ./scripts/build-images.sh
```

---

## 6. CI/CD (GitHub Actions)

El workflow `.github/workflows/ci.yml` tiene:

| Job | Cuándo | Qué hace |
|---|---|---|
| `tests` | push/PR | matriz de tests de los 6 servicios |
| `lambda-test` | push/PR | tests y `package` de la Lambda |
| `compose` | push/PR | valida el compose contra `.env.example` |
| `build-and-push` | push a `main`/`develop` | buildx + push a GHCR con tag `sha` y `latest` |
| `provision` | manual | AWS CLI + `infra/provision.sh` |
| `deploy` | push a `main` + `DEPLOY_ENABLED=true` | SSH al manager + `docker stack deploy` |
| `smoke` | después de deploy | healthcheck + `scripts/e2e.py` |

### Secrets y variables del repo

**Secrets** (Settings → Secrets and variables → Actions):

| Secret | Para qué |
|---|---|
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | job `provision` |
| `MANAGER_HOST` | IP pública del manager |
| `MANAGER_USER` | `ec2-user` (opcional) |
| `SSH_PRIVATE_KEY` | contenido del `.pem` |
| `POSTGRES_USER`, `POSTGRES_PASSWORD` | stack |
| `JWT_SECRET`, `INTERNAL_API_KEY`, `SEED_PASSWORD` | stack |
| `FRONTEND_ORIGINS` | URL del frontend S3 |

**Variables:** `DEPLOY_ENABLED=true` (habilita deploy/smoke), `AWS_REGION=us-east-1`,
`STACK_NAME=recetaya-ep3`.

> Las credenciales del Learner Lab expiran. Para el video alcanza con
> provisionar una vez y dejar las EC2 encendidas; el deploy por SSH no usa AWS
> credentials, solo la llave SSH.

### GHCR público

Después del primer push: GitHub → **Packages** → cada imagen →
**Settings → Change visibility → Public**. Si quedan privadas, agregar
`GHCR_PAT` y hacer login en el manager.

---

## 7. FaaS: comprobante PDF

Flujo:

```
farmacéutico dispensa
  → dispensing-service guarda la dispensación
  → publica en SQS "dispensacion-queue"
  → Lambda Java 21 consume (batch size 1)
  → genera PDF con OpenPDF
  → PUT s3://<bucket>/comprobantes/<recetaId>-<dispensacionId>.pdf
  → log en CloudWatch /aws/lambda/recetaya-ep3-comprobante
```

Código: `lambda-comprobante/`.

```bash
cd lambda-comprobante
mvn test package
ls -lh target/lambda-comprobante.jar
```

Probar en AWS:

1. Hacer una dispensación desde el frontend o `scripts/e2e.py`.
2. Consola SQS → `dispensacion-queue` → ver mensajes.
3. Consola S3 → bucket de comprobantes → `comprobantes/`.
4. CloudWatch → Log groups → `/aws/lambda/recetaya-ep3-comprobante`.

La Lambda es **idempotente a nivel de objeto**: el nombre del PDF depende de
`recetaId` y `dispensacionId`, así que un reintento sobrescribe el mismo objeto.

---

## 8. Frontend en S3

```bash
BUCKET=$(python3 - <<'PY'
import json
print(next(o["OutputValue"] for o in json.load(open("infra/stack-outputs.json")) if o["OutputKey"] == "FrontendBucketName"))
PY
)
MANAGER_IP=$(python3 - <<'PY'
import json
print(next(o["OutputValue"] for o in json.load(open("infra/stack-outputs.json")) if o["OutputKey"] == "ManagerPublicIp"))
PY
)

./scripts/deploy-frontend.sh "$BUCKET" "http://$MANAGER_IP:8080/api"
```

El script copia `frontend/`, genera `config.js` con la URL del gateway y
configura el sitio estático. La URL queda en el output `FrontendUrl`.

> Agregar esa URL a `FRONTEND_ORIGINS` en `swarm/.env` y volver a desplegar el
> stack para que el gateway permita CORS desde S3.

---

## 9. Prueba E2E

```bash
python3 scripts/e2e.py http://localhost:8080/api
# o contra AWS:
SEED_PASSWORD=... COMPROBANTES_BUCKET=... \
  python3 scripts/e2e.py http://<IP-manager>:8080/api
```

El script hace login médico, crea stock, crea receta, espera `RESERVADA`,
login farmacéutico, dispensa y espera `DISPENSADA`. Si `COMPROBANTES_BUCKET`
está definido, verifica el PDF con `aws s3api head-object`.

---

## 10. Matriz rúbrica → evidencia

| IE | Peso | Evidencia | Dónde |
|---|---|---|---|
| IE1 | 10% | Dockerfiles multi-stage, non-root, `.dockerignore`, cache, healthcheck | `*/Dockerfile`, `*/.dockerignore` |
| IE2 | 5% | Contenedores locales y endpoints funcionando | `docker compose ps`, video |
| IE3 | 5% | Stack compatible con Swarm | `swarm/docker-stack.yml` |
| IE4 | 10% | Pipeline test → build → push → deploy | `.github/workflows/ci.yml` |
| IE5 | 10% | CloudFormation + provision | `infra/` |
| IE6 | 5% | Deploy automático y URL pública | job `deploy` + `GatewayUrl` |
| IE7 | 10% | Manager + worker, `docker node ls`, stack | `swarm/bootstrap.sh`, video |
| IE8 | 5% | `docker service scale` y disponibilidad | `swarm/scale.sh`, video |
| IE9 | 5% | Justificación de decisiones | este README, sección 1 |
| IE10 | 10% | Lambda Java 21 + configuración + instrucciones | `lambda-comprobante/` |
| IE11 | 6% | SQS real + DLQ + propósito | CloudFormation, consola AWS |
| IE12 | 4% | Gateway, rutas, JWT, 401/403 | `api-gateway/`, video |
| IE13 | 5% | Dispensing → SQS → Lambda → S3 | `dispensing-service/.../messaging`, Lambda |
| IE14 | 2% | Productores/consumidores y mensajes E2E | logs + `scripts/e2e.py` |
| IE15 | 3% | E2E + escalabilidad | `scripts/e2e.py`, `swarm/scale.sh` |
| IE16 | 3% | Video ordenado, intro/desarrollo/cierre | `docs/GUION_VIDEO.md` |
| IE17 | 2% | Audio claro, volumen estable | guion + grabación |

---

## 11. Problemas frecuentes

| Síntoma | Causa / solución |
|---|---|
| `docker: command not found` en WSL | Abrir Docker Desktop y activar WSL Integration para Ubuntu |
| El PC se congela al compilar | 6 builds Maven en paralelo agotan 8 GB de RAM. Usar `docker compose pull && docker compose up -d --no-build`, o `COMPOSE_PARALLEL_LIMIT=1 docker compose build` con las apps cerradas |
| LocalStack no arranca | Usar la versión fijada `localstack/localstack:2.3.2` (community, sin token) |
| `docker stack deploy` no encuentra imágenes | Packages GHCR privados: hacerlos públicos o `docker login ghcr.io` en el manager |
| Gateway responde 502 | Servicios aún arrancando: `docker service ps` y `docker service logs` |
| Lambda no genera PDF | Revisar `COMPROBANTES_BUCKET`, permisos de `LabRole` y logs en CloudWatch |
| CORS bloquea el frontend S3 | Agregar la URL del bucket a `FRONTEND_ORIGINS` y redeploy |
| Credenciales AWS expiradas | Renovar en Learner Lab; el deploy por SSH sigue funcionando |
| EC2 sin Internet | Verificar ruta 0.0.0.0/0 al IGW y que la subred sea pública |

---

## 12. Entrega

- Repositorio (fork de trabajo): `https://github.com/jjesusdev/RecetasYa`
- Repositorio original: `https://github.com/BenjaminSegovia/RecetasYa`
- Pull Request: `https://github.com/BenjaminSegovia/RecetasYa/pull/10`
- Imágenes: `ghcr.io/jjesusdev/recetaya-*` (públicas o `docker login ghcr.io`)
- Video: _(completar link de YouTube unlisted o Drive)_
- Guion: [`docs/GUION_VIDEO.md`](docs/GUION_VIDEO.md)
- Checklist de Benja: [`docs/CHECKLIST_BENJA.md`](docs/CHECKLIST_BENJA.md)
- Checklist de Jesús: [`docs/CHECKLIST_JESUS.md`](docs/CHECKLIST_JESUS.md)
