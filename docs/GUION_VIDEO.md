# Guion del video — EP3 JVY0101

**Duración objetivo:** 7:30 (rango permitido 3–8 min).
**Formato:** MP4 1080p, audio claro, dos voces.
**Regla:** mostrar siempre la pantalla de lo que se narra; no leer diapositivas.

| Min | Sección | Voz | Qué se muestra |
|---|---|---|---|
| 0:00–0:25 | Intro, equipo, arquitectura | Benja | Diagrama del README / pizarra |
| 0:25–1:10 | Docker local, endpoints, frontend | Jesús | `docker compose ps`, health, frontend |
| 1:10–1:55 | Swarm: manager + worker, stack | Benja | `docker node ls`, `docker service ls`, `docker stack deploy` |
| 1:55–2:45 | CI/CD: GitHub Actions, GHCR, deploy | Benja | pestaña Actions, packages, URL pública |
| 2:45–3:25 | CloudFormation, SQS, DLQ | Benja | consola AWS: stack, colas, DLQ |
| 3:25–4:05 | API Gateway, JWT, 401/403 | Jesús | gateway, ruta, curl sin token |
| 4:05–4:50 | Lambda, S3, CloudWatch | Jesús | código, trigger, PDF, logs |
| 4:50–5:35 | Cola end-to-end | Jesús | SQS, logs de dispensing/inventory/notification |
| 5:35–6:15 | Escalado y decisiones técnicas | Benja | `docker service scale`, `docker service ps` |
| 6:15–7:10 | E2E completo | Jesús | `scripts/e2e.py` + frontend |
| 7:10–7:30 | Cierre y links | Benja | README, repo, gracias |

---

## 0:00–0:25 — Benja

> “Hola, somos Benjamín Segovia y Jesús Muñoz. Este es RecetaYA, una plataforma
> de recetas médicas con microservicios Spring Boot. En la EP3 agregamos el
> despliegue cloud completo: Docker Swarm de dos nodos en EC2, CI/CD con GitHub
> Actions, infraestructura como código con CloudFormation, colas SQS reales y
> una función Lambda que genera comprobantes PDF en S3. Todo el tráfico entra
> por un único API Gateway.”

**Pantalla:** diagrama de arquitectura del README.

---

## 0:25–1:10 — Jesús

> “Partimos en local. Cada microservicio tiene una imagen multi-stage: compila
> con Maven y en runtime solo lleva JRE Alpine, usuario no root, healthcheck y
> límite de memoria para la JVM. `docker compose up --build` levanta los seis
> servicios, PostgreSQL, LocalStack y Mailpit. El gateway queda en 8080 y el
> frontend en 5501.”

**Comandos:**

```bash
docker compose ps
curl http://localhost:8080/actuator/health
```

**Mostrar:** `docker ps`, healthchecks en verde, frontend con login.

---

## 1:10–1:55 — Benja

> “Para cloud usamos Docker Swarm con un manager y un worker. El stack no
> construye imágenes: las descarga de GHCR. Solo el API Gateway publica el
> puerto 8080; PostgreSQL queda fijado al manager y los demás servicios se
> reparten entre los nodos. Los healthchecks y `update_config: start-first`
> permiten actualizar sin cortar el servicio.”

**Comandos:**

```bash
docker node ls
docker service ls
docker service ps recetaya_api-gateway
```

---

## 1:55–2:45 — Benja

> “El pipeline corre tests de los seis servicios y de la Lambda, valida el
> compose, construye las seis imágenes con Buildx y las publica en GHCR con el
> SHA del commit. En `main`, si `DEPLOY_ENABLED` está activo, copia el stack
> por SCP al manager y ejecuta `docker stack deploy`. Al final hace un smoke
> test contra la URL pública.”

**Mostrar:** Actions verde, packages GHCR, job `deploy`, `GatewayUrl`.

---

## 2:45–3:25 — Benja

> “Toda la infraestructura nace de un solo CloudFormation: VPC, dos EC2,
> security group, tres colas SQS con su Dead Letter Queue, dos buckets S3 y la
> Lambda. La DLQ recibe los mensajes que fallan tres veces, así un mensaje
> venenoso no bloquea la cola principal.”

**Mostrar:** stack en consola, `reserva-stock-queue`, `notificacion-queue`,
`dispensacion-queue` y sus DLQ.

---

## 3:25–4:05 — Jesús

> “El API Gateway es Spring Cloud Gateway. Enruta `/api/auth`, `/api/recetas`,
> `/api/inventario` y `/api/dispensaciones`, aplica CORS y cada servicio valida
> el JWT con el mismo secreto. Sin token, el gateway responde 401. Los puertos
> de los microservicios no están publicados: solo el 8080 es alcanzable.”

**Comando:**

```bash
curl -i http://<manager>:8080/api/recetas
```

**Mostrar:** 401/403 y luego 200 con token.

---

## 4:05–4:50 — Jesús

> “La función serverless es una Lambda Java 21 disparada por
> `dispensacion-queue`. Por cada mensaje arma un PDF con OpenPDF, lo sube a
> `s3://<bucket>/comprobantes/<receta>-<dispensacion>.pdf` y deja la traza en
> CloudWatch. El mensaje es autocontenido: la Lambda no consulta bases de datos.”

**Mostrar:** código `ComprobanteHandler`, trigger SQS, objeto en S3, log en
CloudWatch con el tamaño del PDF.

---

## 4:50–5:35 — Jesús

> “Este es el flujo asíncrono completo. El médico crea la receta y
> receta-service publica en `reserva-stock-queue`; inventory-service reserva
> stock, actualiza la receta y publica en `notificacion-queue`;
> notification-service avisa al médico. Cuando el farmacéutico dispensa,
> dispensing-service publica en `dispensacion-queue` y la Lambda genera el
> comprobante. Tres productores y tres consumidores desacoplados.”

**Mostrar:** mensajes en SQS, logs de los tres servicios.

---

## 5:35–6:15 — Benja

> “Swarm permite escalar réplicas con un comando. Pasamos receta-service de una
> a tres réplicas y vemos cómo se distribuyen; el gateway sigue respondiendo
> porque las réplicas comparten la red overlay y el healthcheck controla el
> tráfico. Luego volvemos a una para no consumir recursos de la demo.”

**Comandos:**

```bash
docker service scale recetaya_receta-service=3
docker service ps recetaya_receta-service
curl http://<manager>:8080/actuator/health
docker service scale recetaya_receta-service=1
```

**Decisiones:** mencionar Postgres vs RDS, GHCR vs ECR, CloudFormation vs
Terraform, un solo gateway.

---

## 6:15–7:10 — Jesús

> “Probamos el flujo completo contra la nube: login del médico, creación de
> stock, creación de receta, espera de la reserva, login del farmacéutico,
> dispensación y verificación de DISPENSADA. El script corta si algún paso
> falla. Después revisamos el PDF en S3.”

**Comando:**

```bash
SEED_PASSWORD=... COMPROBANTES_BUCKET=... \
  python3 scripts/e2e.py http://<manager>:8080/api
```

**Mostrar:** salida del script paso a paso y el PDF abierto.

---

## 7:10–7:30 — Benja

> “Con esto queda demostrado el ciclo completo: imágenes eficientes, Swarm de
> dos nodos, pipeline CI/CD, infraestructura como código, colas reales con DLQ
> y una función serverless integrada. El repositorio y el README con las
> instrucciones están en la entrega. Gracias.”

---

## Checklist de grabación

- [ ] Grabar en 1080p, horizontal, con audífonos con micrófono.
- [ ] Cerrar notificaciones y pestañas personales.
- [ ] Fuente de terminal grande (16–18 pt) y fondo oscuro.
- [ ] Dos tomas por sección; cortar silencios y errores.
- [ ] Verificar que se escuchen **las dos voces** y que el volumen sea parejo.
- [ ] Mostrar URLs y consolas sin datos sensibles (credenciales, tokens).
- [ ] Exportar MP4 y subir a YouTube unlisted o Google Drive.
- [ ] Abrir el link en incógnito para confirmar acceso.
- [ ] Pegar el link en AVA y enviarlo al correo del docente.
