# RecetaYA — Resumen del proyecto

> Documento de orientación para el equipo. Explica qué es el proyecto, cómo está armado,
> cómo fluye una receta de principio a fin y cómo levantarlo.

**Índice**

1. [¿Qué es RecetaYA?](#1-qué-es-recetaya)
2. [Stack tecnológico](#2-stack-tecnológico)
3. [Arquitectura: los 5 servicios y el API Gateway](#3-arquitectura-los-5-servicios-y-el-api-gateway)
4. [Roles y permisos](#4-roles-y-permisos)
5. [Estados de una receta](#5-estados-de-una-receta)
6. [Diagrama de flujo del proceso principal](#6-diagrama-de-flujo-del-proceso-principal)
7. [APIs principales](#7-apis-principales)
8. [Cómo levantar el proyecto](#8-cómo-levantar-el-proyecto)
9. [Comandos Maven](#9-comandos-maven)
10. [Ramas de Git](#10-ramas-de-git)
11. [Convenciones de código](#11-convenciones-de-código)
12. [Estado actual y pendientes](#12-estado-actual-y-pendientes)

---

## 1. ¿Qué es RecetaYA?

**RecetaYA** es una plataforma de gestión de recetas médicas para farmacias, construida con
**arquitectura de microservicios**. Permite que:

- Un **médico** registre una receta con los medicamentos y cantidades que receta.
- El sistema **reserve automáticamente el stock** en la sucursal indicada (o detecte falta de stock).
- Un **farmacéutico** vea las recetas con stock reservado y **dispense** los medicamentos.

El usuario trabaja contra una **interfaz web** (`frontend/`, servida con Live Server en
`http://localhost:5501`), que habla con la API a través del **API Gateway** (`:8080`).

El objetivo principal es **digitalizar y desacoplar** el proceso de recetar → reservar stock → dispensar,
para que cada parte del sistema evolucione de forma independiente.

---

## 2. Stack tecnológico

| Capa | Tecnología |
|---|---|
| Lenguaje | Java 21 |
| Framework | Spring Boot 4 (Spring Web MVC, Spring Security, Spring Data JPA) |
| Autenticación | JWT (JSON Web Tokens) con roles, validado en cada servicio |
| Enrutamiento | Spring Cloud Gateway (`api-gateway`, punto de entrada único) |
| Bases de datos | PostgreSQL 16 (una por servicio) |
| Comunicación asíncrona | AWS SQS (emulado localmente con **LocalStack**): `reserva-stock-queue` y `notificacion-queue` |
| Comunicación sincrona | REST (RestClient entre servicios) |
| Notificaciones | JavaMailSender + **Mailpit** en local (SMTP de desarrollo) |
| Contenedores | Docker + Docker Build |
| Orquestación | Docker Compose |
| Build | Maven (wrapper `mvnw`) |
| Mapeo | Lombok |
| Salud / monitoreo | Spring Boot Actuator (`GET /actuator/health`) + `healthcheck` en Docker Compose |
| Pruebas | JUnit 5 + Mockito (**35 tests unitarios** en 5 servicios) + CI en GitHub Actions |
| CI | GitHub Actions (`.github/workflows/ci.yml`): tests por servicio + validación del compose |
| Frontend | HTML + CSS + JavaScript puro (sin frameworks ni build) en `frontend/`, servido con Live Server (`:5501`) |
| CORS | Resuelto en `api-gateway` (`CorsConfig`): orígenes permitidos desde `FRONTEND_ORIGINS` |

---

## 3. Arquitectura: los 5 servicios y el API Gateway

```                       ┌─────────────────────┐
                          │    auth-service     │  :8081
                          │  Login/Register     │
                          │   emite JWT         │
                          └──────────┬──────────┘
                                    token JWT (roles MEDICO / FARMACEUTICO)
                                      ▼
┌──────────────┐  REST   ┌─────────────────────┐  REST   ┌─────────────────────┐
│   receta-    │◄────────│  inventory-service  │◄────────│  dispensing-service │
│   service    │         │      :8083          │         │       :8084         │
│    :8082     │         └──────────┬──────────┘         └─────────────────────┘
└──────┬───────┘                    │
       │ publica mensaje            │ escucha y publica resultado
       ▼                            ▼
   ┌─────────────────────────────────────────────┐
   │            SQS (LocalStack) :4566           │
   │  cola: reserva-stock-queue                  │
   │  cola: notificacion-queue  ──────────────┐  │
   └──────────────────────────────────────────┼──┘
                                              ▼
                              ┌─────────────────────────┐
                              │  notification-service   │  :8085
                              │  consume notificacion-  │
                              │  queue y envía email    │──► Mailpit :1025 / :8025
                              └─────────────────────────┘

   ┌─────────────────────────┐
   │      api-gateway        │  :8080  ← punto de entrada único
   │  /api/<servicio>/**     │     para los clientes
   └─────────────────────────┘
```

**Clientes**: el frontend web (`frontend/`, Live Server `:5501`) es el único
cliente pensado para una persona; el resto de los accesos (curl, pruebas y los
otros servicios entre sí) pasan por el gateway o por los puertos internos.

### Tabla de servicios

| Servicio | Puerto | Base de datos | Responsabilidad |
|---|---|---|---|
| `api-gateway` | 8080 | — | **Punto de entrada único**: enruta `/api/<servicio>/**` a cada servicio |
| `auth-service` | 8081 | `auth_db` (5433) | Registro/login de usuarios, emisión y validación de JWT |
| `receta-service` | 8082 | `receta_db` (5434) | CRUD de recetas, publica eventos de reserva de stock |
| `inventory-service` | 8083 | `inventory_db` (5435) | Stock por sucursal, reserva de stock al recibir el mensaje SQS |
| `dispensing-service` | 8084 | `dispensing_db` (5436) | Registra la entrega (dispensación) de recetas |
| `notification-service` | 8085 | — | Consume `notificacion-queue` y avisa por email al médico (RESERVADA / SIN_STOCK) |

Infraestructura auxiliar:

- **4 bases PostgreSQL** (una por cada servicio con persistencia → *database per service*;
  `notification-service` es un worker sin base de datos).
- **LocalStack** (puerto 4566): emula AWS SQS en local para no depender de una cuenta AWS. Las dos colas se crean automáticamente al arrancar.
- **Mailpit** (SMTP 1025 / web 8025): captura los emails de `notification-service` en local, sin enviar nada a internet.

---

## 4. Roles y permisos

Dos roles, definidos en `auth-service` (`Role.java`) y aplicados en el `SecurityConfig` de cada servicio:

| Rol | Puede |
|---|---|
| **MEDICO** | Crear recetas (`POST /recetas`), listarlas (`GET /recetas`), verlas por id, editarlas (`PUT`) y eliminarlas (`DELETE`) — solo si aún no están reservadas ni dispensadas |
| **FARMACEUTICO** | Ver recetas reservadas (`GET /recetas/reservadas`), consultar recetas (`GET /recetas`, `GET /recetas/{id}`) y dispensar (`POST /dispensaciones`) |
| Cualquiera autenticado | Consultar/CRUD de inventario (`/inventario/**`) |

> Todas las rutas exigen `Authorization: Bearer <token>` (excepto `/auth/**` y `/actuator/**`).
> Los endpoints **internos** (`PATCH /recetas/{id}/estado` y `GET /internal/usuarios/{username}`)
> no usan JWT: exigen la cabecera `X-Internal-Api-Key` con la clave compartida entre servicios.

---

## 5. Estados de una receta

```ACEPTADA_PENDIENTE_RESERVA ──► RESERVADA ──► DISPENSADA
           │
           └──────► SIN_STOCK
```

| Estado | Significado | Quién lo cambia |
|---|---|---|
| `ACEPTADA_PENDIENTE_RESERVA` | Receta creada, aún sin verificar stock | `receta-service` al crear |
| `RESERVADA` | Hay stock suficiente y ya fue descontado | `inventory-service` |
| `SIN_STOCK` | No había stock suficiente en la sucursal | `inventory-service` |
| `DISPENSADA` | El farmacéutico entregó los medicamentos | `dispensing-service` |

---

## 6. Diagrama de flujo del proceso principal

```mermaid
flowchart TD
    Start([Inicio]) --> A[Usuario registra cuenta<br/>POST /auth/register]
    A --> B{¿Usuario ya existe?}
    B -- Sí --> A2[Error: username en uso] --> A
    B -- No --> C[Se guarda hash de contraseña<br/>y se emite JWT con rol]
    C --> D[Usuario inicia sesión<br/>POST /auth/login]
    D --> E{¿Credenciales<br/>válidas?}
    E -- No --> E2[401: usuario o contraseña<br/>incorrectos] --> D
    E -- Sí --> F[Se retorna JWT<br/>rol MEDICO o FARMACEUTICO]

    F --> G[MÉDICO: crea la receta<br/>POST /recetas<br/>paciente, sucursal, medicamentos]
    G --> H[receta-service guarda la receta<br/>con estado ACEPTADA_PENDIENTE_RESERVA]
    H --> I[Publica mensaje en SQS<br/>cola reserva-stock-queue]
    I --> J([Respuesta inmediata 201<br/>médico no queda bloqueado])

    J --> K[inventory-service recibe<br/>el mensaje de la cola]
    K --> L{¿Hay stock suficiente<br/>de TODOS los medicamentos<br/>en la sucursal?}

    L -- Sí --> M[Descuenta el stock<br/>de forma transaccional]
    M --> N[PATCH /recetas/id/estado<br/>→ RESERVADA]
    L -- No --> O[PATCH /recetas/id/estado<br/>→ SIN_STOCK]
    O --> P([Receta no puede dispensarse])

    N --> NF[Publica en SQS<br/>cola notificacion-queue]
    O --> NF
    NF --> NG[notification-service recibe<br/>el resultado de la reserva]
    NG --> NH[Envía email al médico<br/>con el estado de su receta]
    NH --> NI([Email visible en Mailpit<br/>http://localhost:8025])

    N --> Q[FARMACEUTICO consulta<br/>GET /recetas/reservadas]
    Q --> R[FARMACEUTICO dispensa<br/>POST /dispensaciones]
    R --> S{¿Ya existe una<br/>dispensación?}
    S -- Sí --> S2[Error: dispensación ya existe] --> Q
    S -- No --> T[dispensing-service llama a<br/>receta-service GET /recetas/id]
    T --> U{¿Estado = RESERVADA?}
    U -- No --> U2[Error: receta no reservada] --> Q
    U -- Sí --> V[Registra la dispensación<br/>con fecha y farmacéutico]
    V --> W[PATCH /recetas/id/estado<br/>→ DISPENSADA]
    W --> End([Fin: receta entregada])
```

### Diagrama de secuencia (vista técnica)

```mermaid
sequenceDiagram
    actor M as Médico
    participant A as auth-service<br/>:8081
    participant R as receta-service<br/>:8082
    participant Q as SQS<br/>(LocalStack)
    participant I as inventory-service<br/>:8083
    participant N as notification-service<br/>:8085
    actor F as Farmacéutico
    participant D as dispensing-service<br/>:8084

    M->>A: POST /auth/register (con email) | /auth/login
    A-->>M: JWT (rol MEDICO)

    M->>R: POST /recetas (Bearer JWT)
    R->>R: Guarda receta = ACEPTADA_PENDIENTE_RESERVA
    R->>Q: publica ReservaStockMessage en reserva-stock-queue
    R-->>M: 201 Created (respuesta inmediata)

    Q->>I: entrega el mensaje
    I->>I: ¿hayStockSuficiente(sucursal, meds)?
    alt Stock suficiente
        I->>I: reservarStock() [descuenta, @Transactional]
        I->>R: PATCH /recetas/{id}/estado → RESERVADA
    else Sin stock
        I->>R: PATCH /recetas/{id}/estado → SIN_STOCK
    end

    I->>Q: publica NotificacionRecetaMensaje en notificacion-queue
    Q->>N: entrega el mensaje
    N->>A: GET /internal/usuarios/{medicoUsername}
    A-->>N: email del médico
    N->>N: envía email con el estado (RESERVADA / SIN_STOCK)
    Note over N: En local el email se captura en Mailpit :8025

    F->>A: POST /auth/login
    A-->>F: JWT (rol FARMACEUTICO)
    F->>R: GET /recetas/reservadas
    R-->>F: lista de recetas RESERVADA

    F->>D: POST /dispensaciones {recetaId}
    D->>R: GET /recetas/{id} (Bearer JWT de F)
    R-->>D: receta con estado RESERVADA
    D->>D: valida y guarda la dispensación
    D->>R: PATCH /recetas/{id}/estado → DISPENSADA
    D-->>F: 201 Created
```

---

## 7. APIs principales

### api-gateway — `:8080` (punto de entrada único)

No expone lógica propia: solo enruta `/api/<servicio>/**` al servicio correspondiente,
quitando **solo** el prefijo `/api` con `StripPrefix=1` y reenviando el header
`Authorization` tal cual (cada resource server sigue validando su propio JWT).
Ejemplo: `/api/auth/login` llega a auth-service como `/auth/login`.

| Prefijo | Se enruta a |
|---|---|
| `/api/auth/**` | `auth-service` (`:8081`) |
| `/api/recetas/**` | `receta-service` (`:8082`) |
| `/api/inventario/**` | `inventory-service` (`:8083`) |
| `/api/dispensaciones/**` | `dispensing-service` (`:8084`) |

> No hay ruta `/api/notificaciones/**`: `notification-service` es un worker sin
> endpoints REST (solo consume `notificacion-queue`), por lo que enrutarlo al
> gateway produciría siempre 404.

El gateway también resuelve el **CORS** del frontend (`config/CorsConfig`, un
`CorsFilter` de Spring MVC): el frontend corre en `http://localhost:5501` (Live
Server) y la API en `http://localhost:8080`, así que el navegador exige CORS en
cada llamada. Spring Cloud Gateway (variante webmvc) no trae soporte propio y el
preflight `OPTIONS` **no llega a los microservicios** (lo responde el gateway),
por eso se configura aquí y no en cada servicio. Los orígenes salen de
`FRONTEND_ORIGINS` (por defecto `http://localhost:5501` y `http://127.0.0.1:5501`).

### auth-service — `:8081`

| Método | Ruta | Descripción |
|---|---|---|
| POST | `/auth/register` | Crea usuario (username, password, nombreCompleto, email, role) y retorna JWT |
| POST | `/auth/login` | Valida credenciales y retorna JWT |

El endpoint interno siguiente exige la cabecera `X-Internal-Api-Key`
(igual que el `PATCH /recetas/{id}/estado` de receta-service):

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/internal/usuarios/{username}` | Entrega username, nombreCompleto y email (lo usa notification-service) |

### receta-service — `:8082`

| Método | Ruta | Rol | Descripción |
|---|---|---|---|
| POST | `/recetas` | MEDICO | Crea receta y dispara la reserva de stock |
| GET | `/recetas` | MEDICO / FARMACEUTICO | Lista recetas; filtro opcional por estado (`?estado=RESERVADA`) |
| GET | `/recetas/reservadas` | FARMACEUTICO | Lista recetas con stock reservado |
| GET | `/recetas/{id}` | MEDICO / FARMACEUTICO | Detalle de receta |
| PUT | `/recetas/{id}` | MEDICO | Edita receta (solo si no está reservada ni dispensada) |
| DELETE | `/recetas/{id}` | MEDICO | Elimina receta (solo si no está reservada ni dispensada) |
| PATCH | `/recetas/{id}/estado` | interno | Cambia el estado; exige `X-Internal-Api-Key` (lo usan inventory y dispensing) |

### inventory-service — `:8083`

| Método | Ruta | Rol | Descripción |
|---|---|---|---|
| POST | `/inventario` | autenticado | Crea o actualiza stock (medicamento + sucursal) |
| GET | `/inventario` | autenticado | Lista todo el stock |
| GET | `/inventario/{id}` | autenticado | Stock por id |
| PUT | `/inventario/{id}` | autenticado | Actualiza stock |
| DELETE | `/inventario/{id}` | autenticado | Elimina stock |
| — | listener SQS | — | Escucha `reserva-stock-queue` y reserva/amarra stock; publica el resultado en `notificacion-queue` |

### dispensing-service — `:8084`

| Método | Ruta | Rol | Descripción |
|---|---|---|---|
| POST | `/dispensaciones` | FARMACEUTICO | Dispensa una receta (debe estar RESERVADA) |

### notification-service — `:8085`

No tiene endpoints propios para los usuarios: es un worker sin base de datos.

| Componente | Descripción |
|---|---|
| `NotificacionRecetaListener` | Escucha `notificacion-queue` (SQS) y dispara la notificación |
| `NotificacionService` | Busca el email del médico en `auth-service` y le envía un correo con el estado |
| `AuthClient` | Cliente REST que llama a `GET /internal/usuarios/{username}` de `auth-service` |

Canales de salida:

- **En local**: SMTP apunta a **Mailpit** (`:1025`); los emails se ven en
  `http://localhost:8025` sin salir a internet.
- **En producción**: configurar `MAIL_HOST` / `MAIL_PORT` (y credenciales) hacia un
  SMTP real.

### Actuator — presente en todos los servicios

Cada servicio (incluido el gateway) expone estos endpoints **sin JWT**, porque
los consume el `healthcheck` de Docker Compose (se accede al puerto de cada
servicio, no a través del gateway):

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/actuator/health` | Estado real del servicio: responde `status: UP` solo si la app **y** su base de datos responden (el cuerpo incluye también los grupos `liveness`/`readiness`) |
| GET | `/actuator/info` | Información básica de la aplicación |

---

## 8. Cómo levantar el proyecto

### Prerrequisitos

- Docker Desktop instalado y corriendo
- Git
- Una cuenta gratuita en https://app.localstack.cloud (necesaria para obtener un
  Auth Token, ya que LocalStack lo exige incluso en su plan gratuito)

### 1. Clonar el repositorio

```bash
git clone https://github.com/BenjaminSegovia/RecetasYa.git
cd RecetasYa
```

### 2. Configurar el archivo `.env`

Crea un archivo `.env` en la raíz del proyecto (junto a `docker-compose.yml`).
Para no partir de cero, copia la plantilla incluida en el repo:

```bash
cp .env.example .env
```

Luego edita `.env` y rellena tus valores reales:

```bash
LOCALSTACK_AUTH_TOKEN=tu_token_aqui
POSTGRES_USER=recetaya
POSTGRES_PASSWORD=tu_password_aqui
JWT_SECRET=tu_secreto_largo_y_aleatorio_aqui      # mínimo 32 caracteres (HMAC SHA-256)
INTERNAL_API_KEY=clave_interna_para_endpoints_de_servicio
SEED_PASSWORD=contrasena_de_los_usuarios_de_prueba
FRONTEND_ORIGINS=http://localhost:5501,http://127.0.0.1:5501   # orígenes CORS del frontend
```

> Este archivo está en `.gitignore` — cada persona que clone el proyecto
> necesita generar sus propios valores (el token de LocalStack es gratuito
> en app.localstack.cloud). Docker Compose lo lee automáticamente al hacer
> `docker compose up`.
> **Ningún secreto está hardcodeado** ni en el `docker-compose.yml` ni en los
> `application.yaml`: todo viene de estas variables de entorno.

### 3. Levantar todo

```bash
# 1. Levanta todo (bases de datos, LocalStack, Mailpit y los 5 servicios + gateway)
docker compose up --build

# 2. Verificar (los clientes solo necesitan el gateway)
# api-gateway          http://localhost:8080   ← punto de entrada único
#
# Servicios internos (por si necesitas probarlos directo):
# auth-service         http://localhost:8081
# receta-service       http://localhost:8082
# inventory-service    http://localhost:8083
# dispensing-service   http://localhost:8084
# notification-service http://localhost:8085
# LocalStack SQS       http://localhost:4566
# Mailpit (emails)     http://localhost:8025
```

Las dos colas SQS (`reserva-stock-queue` y `notificacion-queue`) se crean
**automáticamente** al arrancar LocalStack; ya no hay que crearlas a mano.
Si ejecutas `docker compose down -v` se borran los volúmenes, pero al volver
a levantar se recrean solas.

El arranque es **por etapas**: las 4 bases de datos, LocalStack y Mailpit
tienen `healthcheck`, y los servicios usan `depends_on: condition:
service_healthy`, así que cada servicio arranca **cuando su infraestructura ya
acepta conexiones** (antes dependía de los reintentos de `restart:
unless-stopped`). Para ver el estado:

```bash
docker compose ps                        # las 12 filas deben quedar "healthy"
curl http://localhost:8081/actuator/health   # status: UP
```

Para correr un servicio en local (fuera de Docker):

```bash
cd receta-service
./mvnw spring-boot:run     # en Windows: mvnw.cmd spring-boot:run
```

### 4. Levantar el frontend

El frontend es HTML/CSS/JS puro (sin Node ni build) y se sirve con **Live
Server** de VS Code:

1. Instala la extensión **Live Server** (Ritwick Dey).
2. Abre la carpeta `frontend/` y haz clic derecho sobre `index.html` →
   **Open with Live Server** (o el botón **Go Live** de la barra de estado).
3. Entra a `http://localhost:5501` e inicia sesión con `medico1` /
   `farma1`.

> El puerto 5501 es el que permite el backend por defecto (`FRONTEND_ORIGINS`
> en `.env` y en el `api-gateway` del compose). Si cambias el puerto de Live
> Server, actualiza esa variable y vuelve a levantar el gateway.

El frontend guarda el JWT en `localStorage` y manda a cada usuario a la
pantalla de su rol; si la sesión expira (401), vuelve solo al login.

**Pantallas:**

| Pantalla | Rol | Qué se puede hacer |
|---|---|---|
| `frontend/index.html` | cualquiera | Login y registro (con selector de rol; pide email obligatorio si el rol es médico, porque por ahí llegan las notificaciones) |
| `frontend/medico.html` | MEDICO | Crear recetas (uno o varios medicamentos), listarlas con filtro por estado, editarlas y eliminarlas |
| `frontend/farmaceutico.html` | FARMACEUTICO | Ver y dispensar las recetas reservadas (lista con auto-refresco cada 15 s) y consultar todas las recetas en solo lectura |
| `frontend/inventario.html` | autenticado | Cargar, editar y eliminar stock por medicamento y sucursal |

| Archivo | Función |
|---|---|
| `frontend/js/api.js` | Configuración de la API, sesión (token en `localStorage`), `fetch` con `Authorization` y helpers de UI |
| `frontend/js/auth.js`, `medico.js`, `farmaceutico.js`, `inventario.js` | Lógica de cada pantalla |
| `frontend/css/styles.css` | Estilos (sin frameworks) |

### Prueba rápida de punta a punta

Todos los ejemplos pasan por el gateway (`:8080`) bajo el prefijo `/api/<servicio>`.

> **Credenciales semilla** (si levantaste con el perfil `seed`, que es el
> default en el compose): ya existen dos usuarios creados, así que puedes
> saltarte los pasos 1 y 2 e ir directo a iniciar sesión con
> `medico1` (médico, con email `medico1@recetasya.cl`) o `farma1`
> (farmacéutico). La contraseña de ambos es la que definiste en
> `SEED_PASSWORD` dentro de `.env`.

```bash
# 1. Registrar un médico (con email, para que pueda recibir notificaciones)
curl -X POST http://localhost:8080/api/auth/register \
  -H "Content-Type: application/json" \
  -d '{"username":"medico1","password":"<tu_password>","nombreCompleto":"Dr. Prueba","email":"medico1@correo.cl","role":"MEDICO"}'

# 2. Registrar un farmacéutico
curl -X POST http://localhost:8080/api/auth/register \
  -H "Content-Type: application/json" \
  -d '{"username":"farma1","password":"<tu_password>","nombreCompleto":"Farma Prueba","role":"FARMACEUTICO"}'

# 3. Cargar stock (con el JWT de cualquier usuario)
curl -X POST http://localhost:8080/api/inventario \
  -H "Authorization: Bearer <TOKEN>" -H "Content-Type: application/json" \
  -d '{"nombreMedicamento":"Ibuprofeno 400mg","sucursal":"Santiago Centro","cantidadDisponible":100}'

# 4. Crear la receta (JWT del médico)
curl -X POST http://localhost:8080/api/recetas \
  -H "Authorization: Bearer <TOKEN_MEDICO>" -H "Content-Type: application/json" \
  -d '{"pacienteNombre":"Juan Pérez","sucursal":"Santiago Centro",
       "medicamentos":[{"nombreMedicamento":"Ibuprofeno 400mg","cantidad":2}]}'

# 5. Ver recetas reservadas (JWT del farmacéutico)
curl http://localhost:8080/api/recetas/reservadas -H "Authorization: Bearer <TOKEN_FARMA>"

# 6. Dispensar (JWT del farmacéutico)
curl -X POST http://localhost:8080/api/dispensaciones \
  -H "Authorization: Bearer <TOKEN_FARMA>" -H "Content-Type: application/json" \
  -d '{"recetaId":1}'
```

Cuando la receta queda `RESERVADA` o `SIN_STOCK`, `notification-service` le
envía un email al médico. En local ese email **no sale a internet**: se captura
en Mailpit y lo ves en http://localhost:8025.

---

## 9. Comandos Maven

No hay un pom raíz: cada servicio es un proyecto Maven independiente con su
**propio wrapper** (`./mvnw`). Los comandos se ejecutan desde la carpeta del
servicio:

```bash
cd auth-service   # o receta-service, inventory-service, dispensing-service, notification-service

./mvnw clean compile    # compilar
./mvnw clean test       # compilar + ejecutar los tests
./mvnw clean package    # compilar + tests + generar el .jar ejecutable
```

> En Windows (PowerShell / CMD) el wrapper es `.\mvnw.cmd` en lugar de `./mvnw`.

El `.jar` ejecutable queda en `target/` con el nombre
`<servicio>-0.0.1-SNAPSHOT.jar`:

```bash
java -jar target/auth-service-0.0.1-SNAPSHOT.jar
```

Notas:

- **`api-gateway` no tiene wrapper propio**: usa el de cualquier otro servicio
  apuntando a su pom, p. ej.
  `cd notification-service && ./mvnw -f ../api-gateway/pom.xml clean package`
  → genera `api-gateway/target/api-gateway-0.0.1-SNAPSHOT.jar`.
  Tampoco tiene tests: solo enruta peticiones (ver pendiente 1).
- Los tests de arranque (`contextLoads`) de auth/receta/inventory/dispensing
  necesitan las BDs levantadas y las variables del `.env`. Para correr **solo
  los tests unitarios** sin infraestructura: `./mvnw test -Dtest=*Test`.
- `notification-service` pasa `./mvnw clean package` completo sin necesitar
  infraestructura (sus tests no requieren LocalStack ni Mailpit).

Tests unitarios por servicio (los que corre el CI, sin infraestructura):

| Servicio | Clases de test | Tests |
|---|---|---|
| `auth-service` | `AuthServiceTest`, `SeedDataConfigTest` | 10 |
| `receta-service` | `RecetaServiceTest`, `EstadoRecetaConstraintMigrationTest` | 9 |
| `inventory-service` | `StockServiceTest`, `ReservaStockListenerTest` | 8 |
| `dispensing-service` | `DispensacionServiceTest` | 3 |
| `notification-service` | `NotificacionServiceTest`, `NotificacionRecetaListenerTest` | 5 |
| `api-gateway` | — | 0 |
| **Total** | **9 clases** | **35** |

---

## 10. Ramas de Git

Repositorio: [github.com/BenjaminSegovia/RecetasYa](https://github.com/BenjaminSegovia/RecetasYa).

| Rama | Rol |
|---|---|
| `main` | Rama estable; es la rama por defecto del repositorio en GitHub. Solo llega por PR desde `develop`. |
| `develop` | Rama de integración: aquí se acumulan los cambios listos para probar antes de pasar a `main`. |
| `feature/*` | Funcionalidad nueva (p. ej. `feature/frontend`): se crea desde `develop` y se integra de vuelta con merge/PR. |
| `fix/*` | Corrección de bugs (p. ej. `fix/seed-email`, `fix/receta-estado-constraint`). |
| `chore/*` | Mantención sin cambio funcional (p. ej. `chore/ci-actualizar-actions`, `chore/frontend-placeholders`). |

Ramas existentes (todas **ya integradas en `develop`** y publicadas en GitHub):

```text
main                                   ← estable, sincronizada con develop vía PR
develop                                ← integración
feature/doc-resumen-gateway
feature/manejador-errores
feature/healthchecks-actuator
feature/ci-github-actions
feature/doc-actualizacion
feature/frontend
fix/seed-email
fix/receta-estado-constraint
chore/ci-actualizar-actions
chore/frontend-placeholders
```

> Como todo ya está integrado, estas ramas se pueden borrar cuando el equipo
> lo decida (`git branch -d <rama>` y eliminarlas de GitHub) para no dejar
> basura. Verificación útil antes de borrar:
> `git branch --merged develop`.

Flujo que se usa en el proyecto:

```bash
git checkout develop            # partir de la rama de integración
git checkout -b feature/x       # crear la rama nueva
# ... cambios y commits ...
git checkout develop            # integrar
git merge --no-ff feature/x     # merge dejando visible la rama en el historial
git push origin develop feature/x
```

### Integración continua (GitHub Actions)

`.github/workflows/ci.yml` se ejecuta en cada **push a `main`/`develop`** y en
cada **Pull Request**:

| Job | Qué hace |
|---|---|
| `tests` | `mvn -Dtest='*Test' test` en los 6 módulos, **en paralelo** (`fail-fast: false`, así ves todos los fallos de una) |
| `compose` | Valida `docker-compose.yml` contra `.env.example`: si alguien agrega una variable al compose sin documentarla en la plantilla, el CI falla |

> El job de tests corre **solo los tests unitarios** (`*Test`): los
> `*ApplicationTests` (con `contextLoads`) necesitan las 4 bases de datos,
> LocalStack y Mailpit, que en CI no existen. Para correrlos haría falta
> Testcontainers (ver pendiente 1 de la sección 12).

---

## 11. Convenciones de código

Los servicios REST (`auth`, `receta`, `inventory`, `dispensing`) comparten la
misma estructura por capas:

```src/main/java/cl/duoc/<servicio>/
├── controller/    → expone la API REST
├── service/       → lógica de negocio (incluye los clientes REST y el publisher SQS)
├── repository/    → acceso a datos (Spring Data JPA)
├── model/         → entidades JPA (Role, Receta, StockMedicamento, Dispensacion...)
├── dto/           → objetos de entrada/salida
├── security/      → SecurityConfig (JWT + X-Internal-Api-Key)
├── config/        → configuración (SqsConfig, SeedDataConfig, EstadoRecetaConstraintMigration)
├── exception/     → excepciones + GlobalExceptionHandler / ErrorResponse
└── messaging/     → publishers/listeners SQS (solo inventory-service)
```

Variaciones:

- **`notification-service`** es un worker sin API REST: solo tiene `config/`,
  `dto/`, `messaging/` y `service/`.
- **`api-gateway`** no sigue la estructura por capas: tiene la clase principal
  y `config/CorsConfig`.
- **`auth-service`** es el único con `JwtService` (emite los JWT); `auth` y
  `receta` además tienen `InternalApiKeyFilter` para sus endpoints internos.

Paquete base: `cl.duoc.<nombre-servicio>`.

### Relaciones JPA (modelo de datos)

Por *database per service*, cada servicio tiene sus propias entidades y **no hay
relaciones JPA entre servicios**. Dentro de cada servicio las tablas son simples
(`Usuario`, `StockMedicamento`, `Dispensacion` no tienen relaciones); la única
relación entre tablas del proyecto está en **receta-service**:

| Relación | Mapeo |
|---|---|
| `Receta` → `DetalleMedicamento` (1 a N) | `@ElementCollection` sobre `List<DetalleMedicamento>` + `@CollectionTable(name = "receta_medicamentos", joinColumns = @JoinColumn(name = "receta_id"))` |

`DetalleMedicamento` es `@Embeddable`: es un valor embebido de la receta, **no
una entidad** (no tiene id propio ni tabla de entidad), por eso se usa
`@ElementCollection` en lugar de `@OneToMany` / `@ManyToOne`, que se reservan
para relaciones entidad ↔ entidad. El `@JoinColumn` define la columna foránea
(`receta_id`) dentro de la tabla de colección `receta_medicamentos`.

---

## 12. Estado actual y pendientes

### Funciona hoy

**Backend y negocio**

- Registro/login con JWT y control de roles.
- Ciclo completo: crear receta → reserva de stock por SQS → dispensación.
- **`notification-service` implementado**: consume `notificacion-queue` y envía un
  email al médico cuando su receta queda `RESERVADA` o `SIN_STOCK`. El endpoint
  interno `GET /internal/usuarios/{username}` de `auth-service` entrega el email.
  En local los emails se capturan en **Mailpit** (`http://localhost:8025`).
- **Endpoints internos protegidos**: `PATCH /recetas/{id}/estado` y
  `GET /internal/usuarios/{username}` exigen la cabecera `X-Internal-Api-Key`
  (`INTERNAL_API_KEY`); los servicios clientes la envían.
- **Manejo de errores centralizado en los 4 servicios REST**: `receta-service`,
  `auth-service`, `inventory-service` y `dispensing-service` comparten el mismo
  `GlobalExceptionHandler` + `ErrorResponse` (`timestamp`, `status`, `error`,
  `message`, `path`, `fieldErrors`), en lugar del error por defecto de Spring.
  `dispensing-service` además traduce los errores que llegan de `receta-service`
  (404 si la receta no existe, 502 si ese servicio falla).
- **Bug corregido en recetas**: el `CHECK` de `recetas.estado` en las bases
  existentes estaba creado con 3 estados (faltaba `SIN_STOCK`, que se agregó
  después al enum y `ddl-auto: update` nunca actualiza constraints), por lo que
  una receta sin stock devolvía **500** en vez de quedar `SIN_STOCK`.
  `EstadoRecetaConstraintMigration` (receta-service) recrea el constraint con
  los estados del enum en cada arranque; es idempotente y no toca datos.
- **Datos semilla** con perfil `seed`: `medico1` (con email) y `farma1` en
  auth-service (contraseña desde `SEED_PASSWORD`); stock de prueba en
  inventory-service. El seed además **completa el `email` si un usuario
  existente quedó sin él** (usuarios creados antes de que existiera el campo
  no recibían notificaciones) y avisa en el arranque con un `WARN` si queda
  algún usuario sin email.

**Frontend**

- **Interfaz web** (`frontend/`): HTML + CSS + JS puro, sin frameworks ni build,
  servido con Live Server (`:5501`). Login/registro, panel del médico (crear,
  editar, eliminar y filtrar recetas), panel del farmacéutico (dispensar las
  reservadas, con auto-refresco) y carga de inventario. El **CORS** se resuelve
  en el `api-gateway` (`CorsConfig`), que es el único punto por donde entra el
  navegador (sección 7 y sección 8.4).

**Fiabilidad y operación**

- **API Gateway** (`:8080`): punto de entrada único; enruta `/api/<servicio>/**`
  a cada servicio, así los clientes no necesitan conocer los puertos internos, y
  resuelve el **CORS** para el frontend (sección 7).
- **Salud verificable**: Actuator en los 6 módulos (`/actuator/health`) y
  `healthcheck` + `depends_on: condition: service_healthy` en el compose; las
  12 contenedores quedan `healthy` y los servicios arrancan en orden.
- **Secretos externalizados**: `JWT_SECRET`, credenciales de PostgreSQL, el token
  de LocalStack, la clave interna, la contraseña de las semillas y los orígenes
  CORS salen de variables de entorno (plantilla en `.env.example`).
- Las colas SQS se crean automáticamente al arrancar LocalStack.
- 5 servicios + gateway + Mailpit contenedorizados con `docker compose up --build`.

**Calidad**

- **CI con GitHub Actions**: tests unitarios de los 6 módulos y validación del
  `docker-compose.yml` en cada push/PR (sección 10).
- **Tests unitarios** (JUnit 5 + Mockito): **35 tests en verde** en 9 clases de
  test — auth 10, receta 9, inventory 8, dispensing 3, notification 5
  (detalle en la sección 9). Además existen 5 `contextLoads`, de los cuales los
  de auth/receta/inventory/dispensing necesitan la infraestructura levantada.

### Pendiente / puntos a mejorar

1. **Sin tests de integración en CI.** Los `*ApplicationTests` no corren porque
   necesitan infraestructura; falta **Testcontainers** (PostgreSQL + LocalStack)
   para poder ejecutarlos dentro del pipeline. Relacionado: `api-gateway` hoy no
   tiene ningún test.
2. **Resiliencia en SQS.** No hay DLQ ni reintentos configurados en
   `ReservaStockListener`, ni **idempotencia**: un mensaje entregado dos veces
   podría descontar stock dos veces.
3. **Sin paginación** en `GET /recetas` e `GET /inventario`: con datos reales
   las respuestas crecerán sin límite.
4. **Sin `README.md` en la raíz** (GitHub solo muestra `RESUMEN_PROYECTO.md`
   si lo renombras) **ni documentación OpenAPI/Swagger** (springdoc) para
   probar la API desde el navegador.
5. **`api-gateway` no tiene wrapper `mvnw` propio**: se usa el de otro servicio
   con `-f ../api-gateway/pom.xml` (sección 9).
6. **El médico no es avisado cuando la receta se dispensa**: `notification-service`
   solo envía emails por `RESERVADA` y `SIN_STOCK` (nadie publica en
   `notificacion-queue` al dispensar).
