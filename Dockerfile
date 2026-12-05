# syntax=docker/dockerfile:1
# Imagen multi-stage del microservicio Pagos (EP2 - IE1)
#  - Etapa build: compila el JAR con Maven (no llega a la imagen final).
#  - Etapa runtime: solo JRE 25 sobre Alpine, usuario no root y HEALTHCHECK.

# ---- Etapa 1: compilación ----
FROM maven:3.10.0-eclipse-temurin-27 AS build
WORKDIR /app
COPY pom.xml ./
RUN for attempt in 1 2 3; do \
        mvn -B -q dependency:go-offline && exit 0; \
        echo "Reintentando descarga de dependencias ($attempt/3)"; \
        sleep 5; \
    done; \
    exit 1
COPY src ./src
# Los controles de calidad ya corrieron en el pipeline (jobs calidad y test)
RUN mvn -B -q package -DskipTests -Dcheckstyle.skip -Dpmd.skip -Dspotbugs.skip -Djacoco.skip

# ---- Etapa 2: runtime mínimo ----
FROM eclipse-temurin:25-jre-alpine
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
# UID/GID numérico 10001: permite a Kubernetes verificar runAsNonRoot
RUN addgroup -S -g 10001 app \
    && adduser -S -u 10001 -G app app \
    && chgrp -R 0 /app \
    && chmod -R g=u /app
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1:8080/actuator/health || exit 1
ENTRYPOINT ["java", "-jar", "app.jar"]
