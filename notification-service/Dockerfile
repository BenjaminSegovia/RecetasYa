# syntax=docker/dockerfile:1.7
# ---------------------------------------------------------------------------
# Imagen de producción multi-stage para notification-service.
#   - Etapa build: compila con Maven y cachea ~/.m2 entre builds.
#   - Etapa runtime: solo JRE Alpine, usuario no root y healthcheck.
# ---------------------------------------------------------------------------
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app

# Primero solo el POM: si las dependencias no cambian, esta capa se reutiliza.
COPY pom.xml .
RUN --mount=type=cache,target=/root/.m2 \
    mvn -B -q dependency:go-offline

COPY src ./src
RUN --mount=type=cache,target=/root/.m2 \
    mvn -B -q clean package -DskipTests

FROM eclipse-temurin:21-jre-alpine AS runtime

# Usuario sin privilegios: si el proceso se compromete, no es root.
RUN addgroup -S app && adduser -S -G app -h /app app
WORKDIR /app

COPY --from=build --chown=app:app /app/target/*.jar app.jar

USER app
EXPOSE 8085

# MaxRAMPercentage hace que la JVM respete el límite de memoria del contenedor.
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=65.0 -XX:+UseSerialGC -Djava.security.egd=file:/dev/./urandom"

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8085/actuator/health || exit 1

LABEL org.opencontainers.image.title="notification-service" \
      org.opencontainers.image.source="https://github.com/BenjaminSegovia/RecetasYa" \
      org.opencontainers.image.description="RecetaYA - notification-service"

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
