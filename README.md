# Pagos — Microservicio de pagos (TicketWave)

Microservicio REST en **Spring Boot** que gestiona los pagos de la plataforma TicketWave
(crear, listar, consultar, actualizar y eliminar pagos). Es la base del pipeline DevOps
que se construye durante el semestre en **DOY0101 Ingeniería DevOps**.

## Requisitos

- Java 25 (Temurin)
- Maven 3.9+

## Ejecutar localmente

```bash
mvn spring-boot:run          # levanta la API en http://localhost:8080
mvn verify                   # compila y ejecuta las pruebas
```

## Endpoints

| Método | Ruta | Descripción |
| --- | --- | --- |
| GET | `/api/pagos` | Lista todos los pagos |
| GET | `/api/pagos/{id}` | Obtiene un pago |
| POST | `/api/pagos` | Crea un pago |
| PUT | `/api/pagos/{id}` | Actualiza un pago |
| DELETE | `/api/pagos/{id}` | Elimina un pago |

## Contenedor Docker

```bash
docker build -t pagos-svc:local .
docker run -d --name pagos -p 8080:8080 pagos-svc:local
docker inspect --format '{{.State.Health.Status}}' pagos   # healthy
scripts/pruebas-aceptacion.sh localhost:8080                 # pruebas de aceptación

# Pruebas unitarias, BDD y cobertura dentro de un contenedor
docker build --target test -t pagos-svc-test . && docker run --rm pagos-svc-test
```

Imagen multi-stage (Maven → JRE 25 Alpine), usuario `app` sin privilegios y `HEALTHCHECK`
sobre `/actuator/health`. El `.dockerignore` deja fuera del contexto todo lo que no es `pom.xml` y `src/`.

## Pipeline CI/CD

(`auditoria` + Gitleaks ∥ `calidad` → `test` ∥ `test-contenedor` → `seguridad` ∥ `sonarqube`) → `docker` →
(`aceptacion` ∥ `deploy` ∥ `kubernetes`) → `publicar-dockerhub` → **aprobación** → `produccion` (Kubernetes + Istio).
Detalle de cada etapa y de la política de bloqueo en [docs/ep2-pipeline-cicd.md](docs/ep2-pipeline-cicd.md).

## Documentación de la API

- Swagger UI: <http://localhost:8080/swagger-ui.html>
- OpenAPI (JSON): <http://localhost:8080/v3/api-docs>
- Redoc: <http://localhost:8080/redoc.html>

## Pruebas

- **Unitarias (JUnit 5 + Mockito):** `PagoServiceTest`, `PagoControllerTest`, `OpenApiConfigTest`.
- **Comportamiento (BDD con Cucumber):** escenarios en `src/test/resources/cucumber/pagos.feature`,
  ejecutados contra la API levantada en un puerto aleatorio. Reporte HTML en `target/cucumber/cucumber.html`.

```bash
mvn verify
```

## Flujo de trabajo y buenas prácticas

El proyecto usa **GitFlow** (`main`, `develop`, `feature/*`, `release/*`, `hotfix/*`).
La guía completa con naming de ramas, Conventional Commits, flujos de merge, estrategia de
revisión, estructura de carpetas y versionado está en
[docs/guia-buenas-practicas.md](docs/guia-buenas-practicas.md).

## Documentación por evaluación

- **EP1 — Flujo de trabajo DevOps (GitFlow + GitHub Actions):** [docs/ep1-flujo-devops.md](docs/ep1-flujo-devops.md)
- **EP2 — Pipeline CI/CD (contenedores, pruebas, seguridad, despliegue y orquestación):** [docs/ep2-pipeline-cicd.md](docs/ep2-pipeline-cicd.md)
- **EP3 — Observabilidad en AWS (EKS, Istio, Kiali, CloudWatch) y cumplimiento:** [docs/ep3-observabilidad-cumplimiento.md](docs/ep3-observabilidad-cumplimiento.md)
- **Examen final (EFT) — mapa de la pauta y guía de presentación:** [docs/examen-final.md](docs/examen-final.md)
