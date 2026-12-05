# Checklist de Jesús (implementación y despliegue)

## A. Local

- [ ] Docker Desktop abierto y WSL Integration activa.
- [ ] `cp .env.example .env` y completar secretos (LocalStack 2.3.2 no usa token).
- [ ] PC con poca RAM: `docker compose pull && docker compose up -d --no-build`
      (usa las imágenes de GHCR; evita compilar 6 Maven en paralelo).
- [ ] Si se compila: `COMPOSE_PARALLEL_LIMIT=1 docker compose build` y luego `up -d`.
- [ ] `docker compose ps` → 13 contenedores healthy.
- [ ] `curl http://localhost:8080/actuator/health`
- [ ] `python3 scripts/e2e.py http://localhost:8080/api`
- [ ] Abrir http://localhost:5501 y probar login `medico1` / `farma1`.

## B. Código

- [ ] Revisar `git diff` y que no haya `.env`, `.pem` ni tokens.
- [ ] `mvn test` de los 6 servicios (o dejar que CI lo haga).
- [ ] `mvn -f lambda-comprobante/pom.xml test package`.
- [ ] Commit y push de `feature/ep3-cloud` al fork.
- [ ] Abrir PR al repo original (o avisar a Benja).

## C. AWS

- [ ] Learner Lab iniciado; credenciales exportadas.
- [ ] `aws sts get-caller-identity` funciona.
- [ ] `./infra/provision.sh` termina sin errores.
- [ ] `infra/stack-outputs.json` tiene ManagerPublicIp y GatewayUrl.
- [ ] `./swarm/bootstrap.sh <manager> <worker>`
- [ ] `swarm/.env` completo; `./swarm/deploy.sh <manager>`
- [ ] `docker node ls` → 2 nodos Ready.
- [ ] `docker service ls` → 8 servicios con réplicas.
- [ ] Gateway público responde UP.
- [ ] `scripts/deploy-frontend.sh <bucket> <gateway>/api`
- [ ] Agregar URL de S3 a `FRONTEND_ORIGINS` y redeploy.
- [ ] `scripts/e2e.py` contra AWS.
- [ ] Dispensar y ver PDF en S3 + log en CloudWatch.
- [ ] `docker service scale recetaya_receta-service=3` y volver a 1.

## D. CI/CD

- [ ] Push a `develop` → job `build-and-push` verde en GHCR.
- [ ] Packages públicos (o login GHCR en manager).
- [ ] Benja agregó secrets y `DEPLOY_ENABLED=true`.
- [ ] Push a `main` → `deploy` + `smoke` verdes.
- [ ] Probar `workflow_dispatch` con `provision=true`.

## E. Video y entrega

- [ ] Grabar secciones según `docs/GUION_VIDEO.md`.
- [ ] Revisar audio de ambos, sin ruido.
- [ ] Editar MP4 1080p, subir a YouTube unlisted/Drive.
- [ ] Probar link en incógnito.
- [ ] Subir a AVA (encargo + video).
- [ ] Benja envía correo al docente con repo + video.

## F. Seguridad antes de entregar

- [ ] `git grep -nE "(aws_secret|session_token|BEGIN RSA|password=)"` no muestra secretos.
- [ ] `.env` y `swarm/.env` están en `.gitignore`.
- [ ] El bucket de comprobantes es privado.
- [ ] Solo el 8080 está abierto a Internet; SSH/Mailpit restringidos.
- [ ] `LabRole` no tiene permisos extraños (es el rol del lab).
