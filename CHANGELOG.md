# Changelog

Formato basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y versionado semántico.

## [1.3.4] - 2026-11-30

### Documentación
- Justificación del modelo GitFlow y reflexiones personales de la EP1, EP2 y EP3 (PR #46).

## [1.3.3] - 2026-11-29

### Documentación
- Evidencias de la EP3 (21 capturas), protección de ramas y decisión basada en monitoreo (PR #43).

## [1.3.2] - 2026-11-29

### Corregido
- `deploy-eks.sh` reemplaza los nodos que no se registran tras reiniciar el Learner Lab; versión fija del plugin de SonarCloud (PR #39).
- Se desactiva la auto-instrumentación OpenTelemetry del add-on de CloudWatch, que generaba respuestas 5xx falsas detectadas en el dashboard (PR #40).

## [1.3.1] - 2026-11-29

### Corregido
- El job `deploy-eks` detecta al inicio las credenciales canceladas del Learner Lab (PR #36).

## [1.3.0] - 2026-11-29

### Agregado
- Despliegue automático en Amazon EKS (ECR, Istio) con Prometheus, Kiali y Grafana (PR #29).
- Observabilidad en Amazon CloudWatch: Container Insights, logs, filtros de métricas, alarmas y dashboard `pagos-observabilidad` (PR #29).
- Métricas del pipeline (tiempo de despliegue, cobertura) publicadas en CloudWatch (PR #29).
- Auditoría automática de cumplimiento en el pipeline (PR #30).
- Documentación de la EP3 (PR #33).

## [1.2.0] - 2026-11-28

### Agregado
- Imagen Docker multi-stage, no root y con HEALTHCHECK; Spring Boot Actuator (PR #10).
- Análisis estático (Checkstyle, PMD, SpotBugs) y cobertura JaCoCo 100% en el pipeline (PR #11).
- Despliegue automático en Docker Swarm y orquestación en Kubernetes con kind (PR #12).
- Dependabot, Snyk, SonarCloud y Trivy con bloqueo del pipeline; política `.snyk` (PR #13, #15).
- Pipeline sin acciones de terceros (PR #18).
- Documentación de la EP2 (PR #16).

## [1.1.0] - 2026-11-28

### Agregado
- Documento de la EP1 con trazabilidad de Pull Requests y rol de GitHub Actions (PR #7).

## [1.0.1] - 2026-11-28

### Corregido
- Texto duplicado y con errores en la página de inicio (`index.html`).
- Pie de página ubicado fuera de `<body>` (HTML inválido).

## [1.0.0] - 2026-11-28

### Agregado
- API REST de pagos (CRUD) con Spring Boot, Spring Data JPA y H2.
- Documentación OpenAPI con Swagger UI y Redoc (PR #1).
- Pruebas de comportamiento BDD con Cucumber (PR #2).
- Guía de buenas prácticas del repositorio y plantilla de Pull Request (PR #3).
- Acción de GitHub Actions que compila y prueba en cada push a `develop` y PR a `main`.
