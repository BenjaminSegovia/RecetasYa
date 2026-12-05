# Checklist de Benjamín (dueño del repo)

> Objetivo: que Benja tenga participación real y que la entrega no se caiga por
> permisos, secrets o video. Jesús hace la implementación y la infraestructura;
> Benja maneja GitHub, revisa/mergea, graba su parte y hace la entrega formal.

## 1. GitHub (hoy, 20–30 min)

- [ ] Dar **Admin** a `jjesusdev` en `BenjaminSegovia/RecetasYa`
      (Settings → Collaborators) **o** agregar él los secrets del punto 2.
- [ ] Settings → Actions → General → Workflow permissions:
      **Read and write permissions** → Save.
- [ ] Settings → Secrets and variables → Actions → **New repository secret**:

| Secret | Valor |
|---|---|
| `AWS_ACCESS_KEY_ID` | credencial del Learner Lab de Jesús |
| `AWS_SECRET_ACCESS_KEY` | credencial del Learner Lab |
| `AWS_SESSION_TOKEN` | token de sesión del Learner Lab |
| `MANAGER_HOST` | IP pública del manager (la pasa Jesús) |
| `MANAGER_USER` | `ec2-user` |
| `SSH_PRIVATE_KEY` | contenido completo de `recetaya-ep3.pem` |
| `POSTGRES_USER` | `recetaya` |
| `POSTGRES_PASSWORD` | password larga |
| `JWT_SECRET` | 32+ caracteres |
| `INTERNAL_API_KEY` | clave interna |
| `SEED_PASSWORD` | password de `medico1`/`farma1` |
| `FRONTEND_ORIGINS` | URL del frontend S3 |

- [ ] Settings → Secrets and variables → Actions → **Variables**:
      `DEPLOY_ENABLED=true`, `AWS_REGION=us-east-1`, `STACK_NAME=recetaya-ep3`.
- [ ] Después del primer build: GitHub → **Packages** → cada imagen
      (`recetaya-auth-service`, `recetaya-receta-service`, etc.) →
      Settings → Change visibility → **Public**. Jesús puede hacerlo porque
      las imágenes se publican bajo su usuario `jjesusdev`; si quedan privadas,
      hay que hacer `docker login ghcr.io` en el manager.
- [ ] Revisar y aprobar el PR:
      https://github.com/BenjaminSegovia/RecetasYa/pull/10
      (`feature/ep3-cloud` → `develop` → `main`).
- [ ] Verificar que el pipeline quede verde (los tests ya pasaron; el build de
      imágenes corre en el fork `jjesusdev/RecetasYa`).

> Si no quiere dar Admin: puede agregar los secrets él mismo y mergear el PR;
> Jesús igual puede hacer push a la rama porque tiene permiso de escritura.

## 2. AWS (cuando Jesús avise, 20 min)

- [ ] Entrar a la consola del Learner Lab (Jesús comparte las credenciales por
      un gestor de passwords, no por WhatsApp).
- [ ] Revisar el stack `recetaya-ep3` en CloudFormation: 2 EC2, 3 SQS + DLQ,
      2 S3, Lambda y trigger.
- [ ] Confirmar que el gateway responde:
      `http://<IP-manager>:8080/actuator/health`.
- [ ] Revisar un PDF en el bucket de comprobantes y un log en CloudWatch.

## 3. README y video (día de grabación)

- [ ] Revisar la sección **“Decisiones técnicas”** del README (IE9) y agregar
      o corregir lo que quiera.
- [ ] Grabar sus secciones del guion:
      - 0:00–0:25 intro y arquitectura.
      - 1:10–1:55 Swarm.
      - 1:55–2:45 CI/CD.
      - 2:45–3:25 CloudFormation/SQS.
      - 5:35–6:15 escalado y decisiones.
      - 7:10–7:30 cierre.
- [ ] Editar el video (CapCut/Canva), exportar MP4 1080p.
- [ ] Subirlo a YouTube unlisted o Drive y probar el link en incógnito.
- [ ] Enviar el correo al docente con:
      - link del repo,
      - link del video,
      - README,
      - nombres de ambos integrantes.

## 4. Mensaje listo para copiar/pegar

```text
Hola Benja, la EP3 ya está implementada y el CI está verde. Falta desplegar en AWS
(necesito las credenciales del Learner Lab) y grabar el video. Necesito que hagas tu parte:

1) GitHub:
   - Dame Admin en BenjaminSegovia/RecetasYa o agrega tú los secrets.
   - Activa Actions con "Read and write permissions".
   - Revisa y mergea el PR: https://github.com/BenjaminSegovia/RecetasYa/pull/10
     (feature/ep3-cloud -> develop -> main). Los tests ya están verdes.
   - Las 6 imágenes de GHCR ya están públicas y se pueden descargar sin login.

2) Secrets/variables: te paso la lista exacta y las credenciales del Learner Lab
   por Bitwarden/1Password. No las subas al repo.

3) AWS:
   - Revisa el stack recetaya-ep3 (2 EC2, 3 SQS + DLQ, 2 S3, Lambda).
   - Confirma que el gateway responde y que hay un PDF en S3.

4) README/video:
   - Revisa la sección "Decisiones técnicas".
   - Graba tus secciones: intro, Swarm, CI/CD, CloudFormation/SQS, escalado y cierre.
   - Edita y sube el video (YouTube unlisted o Drive).
   - Manda el correo al docente con repo + video.

Yo hago Docker, Swarm, CloudFormation, Lambda, CI/CD, E2E y el frontend S3.
¿Te parece? Con que me confirmes el Admin o los secrets, sigo.
```
