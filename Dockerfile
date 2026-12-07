# syntax=docker/dockerfile:1
# Imagen multi-stage del microservicio Pagos
#  - deps:    descarga las dependencias de Maven una sola vez (capa en caché).
#  - test:    imagen de pruebas; al ejecutarla corre JUnit + Cucumber + JaCoCo DENTRO del contenedor (EFT - IE7).
#  - build:   compila el JAR (no llega a la imagen final).
#  - runtime: solo JRE 25 sobre Alpine, usuario no root y HEALTHCHECK (imagen que se publica).

# ---- Etapa 1: dependencias ----
FROM maven:3.9-eclipse-temurin-25 AS deps
WORKDIR /app
# Maven Central limita las descargas desde runners compartidos (HTTP 429): se usa su espejo
# oficial en Google Cloud y, además, reintentos con espera creciente.
COPY docker/maven-settings.xml /root/.m2/settings.xml
COPY pom.xml ./
RUN for attempt in 1 2 3; do \
        mvn -B -q dependency:go-offline && exit 0; \
        echo "Reintentando descarga de dependencias ($attempt/3)"; \
        sleep $((attempt * 20)); \
    done; \
    exit 1

# ---- Etapa 2: pruebas dentro del contenedor ----
FROM deps AS test
COPY src ./src
# El análisis estático corre en el job "calidad"; aquí: pruebas unitarias, BDD y cobertura 100%
CMD ["mvn", "-B", "verify", "-Dcheckstyle.skip", "-Dpmd.skip", "-Dspotbugs.skip"]

# ---- Etapa 3: compilación ----
FROM deps AS build
COPY src ./src
# Los controles de calidad y pruebas ya corrieron en el pipeline (jobs calidad, test y test-contenedor)
RUN mvn -B -q package -DskipTests -Dcheckstyle.skip -Dpmd.skip -Dspotbugs.skip -Djacoco.skip

# ---- Etapa 4: runtime mínimo (imagen publicada) ----
FROM eclipse-temurin:25-jre-alpine
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
# apk upgrade aplica los parches de seguridad de Alpine publicados después de la imagen base
# (Trivy bloquea CVE HIGH/CRITICAL con parche disponible).
# UID/GID numérico 10001: permite a Kubernetes verificar runAsNonRoot
RUN apk upgrade --no-cache \
    && addgroup -S -g 10001 app \
    && adduser -S -u 10001 -G app app \
    && chgrp -R 0 /app \
    && chmod -R g=u /app
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1:8080/actuator/health || exit 1
ENTRYPOINT ["java", "-jar", "app.jar"]
