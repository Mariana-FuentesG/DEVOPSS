# Examen Final Transversal (EFT) — Automatización completa del microservicio Pagos

Documento de la Evaluación Final Transversal de DOY0101 Ingeniería DevOps. Reúne en un solo lugar lo
construido en la [EP1](ep1-flujo-devops.md), la [EP2](ep2-pipeline-cicd.md) y la
[EP3](ep3-observabilidad-cumplimiento.md), y describe lo que se agregó para el examen: **pruebas dentro del
contenedor**, **publicación en Docker Hub**, **escaneo de secretos con Gitleaks**, **pruebas de aceptación**
y un **paso a producción con aprobación manual** sobre Kubernetes con **Istio, Prometheus y Kiali**.

Repositorio: <https://github.com/Mariana-FuentesG/DEVOPSS>

## 1. Mapa de la pauta (Ítem I — Encargo)

### 1.1 Entorno, repositorio y branching

| Requisito | Evidencia en el repositorio |
| --- | --- |
| Esquema de branches: `main` como rama principal y ramas temporales `feature/*` y `hotfix/*` con descripción del cambio | Modelo GitFlow (`main`, `develop`, `feature/*`, `release/*`, `hotfix/*`): [guía, secciones 1 y 2](guia-buenas-practicas.md) |
| Flujo con una nueva característica y un hotfix usando pull requests | Feature: PR #1, #2, #3 … #50 (`feature/examen-final`). Hotfix: PR #5 `hotfix/texto-pagina-inicio` → `main` con back-merge a `develop` ([EP1, sección 2](ep1-flujo-devops.md)) |
| Propósito y uso de cada branch | [Guía de buenas prácticas](guia-buenas-practicas.md): ramas, Conventional Commits, flujos de merge, revisión, SemVer y comandos Git |

### 1.2 Automatización con GitHub Actions y Docker

| Requisito | Evidencia |
| --- | --- |
| Dockerfile para contenerizar la aplicación | [`Dockerfile`](../Dockerfile) multi-stage: `deps` → `test` → `build` → runtime JRE 25 Alpine, usuario no root 10001, `HEALTHCHECK` |
| GitHub Actions automatiza el ciclo | [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) (13 jobs, sección 2) |
| Construcción de la imagen Docker | Job `docker` (etiqueta = SHA del commit, etiquetas OCI, Trivy, prueba de humo) |
| **Pruebas unitarias dentro del contenedor** | Job `test-contenedor`: `docker build --target test` y `docker run` ejecutan JUnit + Cucumber + JaCoCo 100% dentro del contenedor; los reportes se publican como artefacto `reportes-pruebas-contenedor` |
| **Publicación en Docker Hub si las pruebas son exitosas** | Job `publicar-dockerhub`: solo corre si pasaron pruebas, Snyk, Sonar, Trivy, **aceptación**, Swarm y Kubernetes. Publica `pagos-svc:<sha>`, `:<rama>` y, en `main`, `:<versión>` y `:latest` |
| Acciones en cada push a `develop` y en PR a `main` | `on: push [main, develop]` y `pull_request [main, develop]` |

### 1.3 Análisis de código y seguridad

| Requisito | Evidencia |
| --- | --- |
| SonarQube en cada pull request a `main` | Job `sonarqube` (SonarCloud, `sonar.qualitygate.wait=true`) |
| Dependencias y **escaneo de secretos** | Snyk (job `seguridad`, bloquea severidad alta), Dependabot ([`.github/dependabot.yml`](../.github/dependabot.yml)), **Gitleaks** (job `auditoria`) y reglas de secretos de [`audit/auditoria.sh`](../audit/auditoria.sh) |
| Interrumpir el despliegue ante problemas críticos | Todas las compuertas bloquean (`exit-code 1`, Quality Gate, severidad alta); ningún job usa `continue-on-error`. Demostrado en los PR #31 (seguridad) y #32 (calidad) |

### 1.4 Despliegue seguro y continuo

| Requisito | Evidencia |
| --- | --- |
| Despliegue continuo en producción simulada con Kubernetes | Jobs `kubernetes` (kind: rollout, HPA, auto-reparación) y `produccion` (kind + Istio con la imagen de Docker Hub). En EP3 también en **Amazon EKS** (job `deploy-eks`) |
| Istio para redes y métricas | Job `produccion`: Istio 1.26.2, sidecar `istio-proxy` en cada pod, consulta `istio_requests_total` en Prometheus y API de Kiali. En EKS: Istio + Kiali + Grafana ([EP3, sección 3](ep3-observabilidad-cumplimiento.md)) |
| AWS CloudWatch para analizar métricas | Container Insights, filtros de métricas, alarmas con SNS y dashboard `pagos-observabilidad` ([EP3, secciones 3 y 4](ep3-observabilidad-cumplimiento.md); evidencias en `docs/evidencias-ep3/`) |
| **Pruebas de aceptación antes de producción** | Job `aceptacion` con [`scripts/pruebas-aceptacion.sh`](../scripts/pruebas-aceptacion.sh) (8 escenarios de negocio); se repiten dentro del clúster de producción |
| **Políticas de seguridad en GitHub con revisiones y aprobaciones** | Ruleset de `main` y `develop` (PR obligatorio, 6 checks requeridos, sin force push ni borrado) + **environment `production` con revisor obligatorio**: los jobs `produccion` y `deploy-eks` esperan aprobación manual |

## 2. Pipeline completo

```mermaid
flowchart LR
    A[auditoria<br/>reglas + Gitleaks] --> E
    B[calidad<br/>Checkstyle · PMD · SpotBugs] --> C[test<br/>JUnit · Cucumber · JaCoCo 100%]
    B --> TC[test-contenedor<br/>pruebas dentro de Docker]
    C --> S1[seguridad<br/>Snyk] --> E
    C --> S2[sonarqube<br/>Quality Gate] --> E
    TC --> E[docker<br/>build · Trivy · humo]
    E --> AC[aceptacion<br/>8 escenarios]
    E --> SW[deploy<br/>Docker Swarm]
    E --> K8[kubernetes<br/>kind · HPA]
    AC --> DH[publicar-dockerhub]
    SW --> DH
    K8 --> DH
    DH --> P{{aprobación<br/>environment production}}
    P --> PR[produccion<br/>kind · Istio · Prometheus · Kiali]
    AC -. si AWS_DEPLOY_ENABLED .-> EKS[deploy-eks<br/>ECR · EKS · CloudWatch]
```

| Evento | Qué se ejecuta |
| --- | --- |
| Pull request a `develop` o `main` | Auditoría, calidad, pruebas (runner y contenedor), Snyk, SonarCloud, Docker/Trivy, aceptación, Swarm y Kubernetes. **No publica ni despliega a producción.** |
| Push a `develop` | Lo anterior + publicación en Docker Hub (etiquetas `<sha>` y `develop`) |
| Push a `main` (release o hotfix) | Lo anterior + Docker Hub (`<versión>`, `latest`) + **producción con aprobación manual** |

La misma imagen que pasó Trivy y la prueba de humo se guarda como artefacto y se **promueve** sin
reconstruirse: a aceptación, a Docker Swarm y a Kubernetes (kind), luego a Docker Hub y desde Docker Hub a producción. Así lo que se
prueba es exactamente lo que se despliega.

## 3. Lo nuevo del examen

### 3.1 Pruebas dentro del contenedor

La etapa `test` del [`Dockerfile`](../Dockerfile) parte de la misma imagen `maven:3.9-eclipse-temurin-25`
con la que se compila. Al ejecutarla corre `mvn verify`: pruebas unitarias (JUnit 5 + Mockito + MockMvc),
escenarios BDD (Cucumber) y la regla de cobertura de JaCoCo (100% de líneas). Si alguna falla, el contenedor
termina con código distinto de 0 y el job `test-contenedor` detiene el pipeline antes de construir la imagen
final. Esta etapa no llega a la imagen publicada, que sigue teniendo solo el JRE.

### 3.2 Pruebas de aceptación

[`scripts/pruebas-aceptacion.sh`](../scripts/pruebas-aceptacion.sh) prueba la API como caja negra sobre el
contenedor real: servicio disponible, registrar un pago (201), consultarlo, verlo en el listado, confirmarlo
(PUT → `PAGADO`), rechazar datos inválidos (400), pago inexistente (404) y eliminarlo (204 → 404). Si un
escenario falla, el script termina con error y no se publica la imagen ni se habilita producción. Los mismos
escenarios se vuelven a ejecutar dentro del clúster de producción, a través de la malla de Istio.

### 3.3 Docker Hub

| Configuración | Dónde |
| --- | --- |
| Variable `DOCKERHUB_USERNAME` | Settings → Secrets and variables → Actions → **Variables** |
| Secreto `DOCKERHUB_TOKEN` (access token de Docker Hub, permiso *Read & Write*) | Settings → Secrets and variables → Actions → **Secrets** |

El token nunca se escribe en el código: se lee desde los secretos y se entrega a `docker login` por
`--password-stdin`.

### 3.4 Producción con aprobación manual, Istio y métricas

El job `produccion` usa el environment **`production`** (Settings → Environments), configurado con
*Required reviewers*. Cuando llega a ese punto, GitHub pausa la ejecución y muestra **Review deployments**;
solo después de aprobar se crea el clúster, se instala Istio (perfil demo) con Prometheus y Kiali, se
despliega la imagen descargada desde Docker Hub en el namespace `pagos` con inyección del sidecar, se
ejecutan las pruebas de aceptación y se consulta en Prometheus la métrica `istio_requests_total` del
microservicio (total y por código de respuesta). El resultado queda en el resumen de la ejecución.

### 3.5 Amazon EKS y CloudWatch

El despliegue en **EKS con CloudWatch** se implementó y evidenció en la EP3 (capturas en
`docs/evidencias-ep3/`). Ese entorno depende de las credenciales temporales del AWS Academy Learner Lab;
como el curso del laboratorio ya cerró, el job `deploy-eks` quedó condicionado a la variable
`AWS_DEPLOY_ENABLED=true`. Si se vuelve a tener un laboratorio activo, basta con actualizar los secretos de
AWS y activar la variable: el job también exige la aprobación del environment `production`.

### 3.6 Escaneo de secretos

El job `auditoria` ejecuta **Gitleaks 8.21.2** sobre todo el código (bloquea si encuentra una credencial) y la
auditoría propia ahora también verifica que existan las nuevas compuertas: Gitleaks, pruebas en contenedor,
pruebas de aceptación y producción protegida con aprobación.

## 4. Guía para la presentación (Ítem II)

| Tema | Qué mostrar en el repositorio |
| --- | --- |
| 1. Flujos de trabajo DevOps | Ramas y PR en GitHub (feature #50, hotfix #5, releases), ruleset de `main`/`develop`, [guía de buenas prácticas](guia-buenas-practicas.md), pestaña Actions |
| 2. Uso de contenedores | [`Dockerfile`](../Dockerfile) por etapas, usuario no root, `HEALTHCHECK`, `.dockerignore`, job `test-contenedor`, imagen en Docker Hub |
| 3. Escalabilidad y seguridad | Límites de recursos, HPA, réplicas, Snyk, Trivy, Gitleaks, SonarCloud, Dependabot, auditoría |
| 4. Orquestación de contenedores | [`docker-compose.yml`](../docker-compose.yml) (Swarm), [`k8s/`](../k8s), jobs `kubernetes` y `produccion`, EKS de la EP3 |
| 5. Monitoreo y logging | Istio + Prometheus + Kiali (job `produccion`), `/actuator/prometheus`, CloudWatch y dashboard de la EP3 |

Para la demostración en vivo conviene abrir la ejecución más reciente de `main`, mostrar el job
`produccion` esperando aprobación, aprobarlo y revisar el resumen con las métricas de Istio.

## 5. Evidencias del examen final

Ejecución de `main` [#114](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/48189085724) (release 1.4.1, hotfix `hotfix/metricas-istio`):

| # | Evidencia | Archivo |
| --- | --- | --- |
| 1 | Pipeline completo en verde, detenido esperando la aprobación del environment `production` | [eft-01](evidencias-eft/eft-01-pipeline-esperando-aprobacion.jpg) |
| 2 | Despliegue pendiente de revisión (`production` — *Review needed*) | [eft-02](evidencias-eft/eft-02-despliegue-pendiente-production.jpg) |
| 3 | Ejecución de `main` terminada con éxito después de la aprobación | [eft-03](evidencias-eft/eft-03-pipeline-main-success.png) |
| 4 | Regla de protección: despliegue aprobado por Mariana-FuentesG en `production` | [eft-04](evidencias-eft/eft-04-aprobacion-production.jpg) |
| 5 | Producción: imagen `marianafuentes/pagos-svc` desde Docker Hub, 8/8 pruebas de aceptación, Istio 1.26.2 con sidecar, `istio_requests_total` = 70 (200: 60, 404: 10) en Prometheus y API de Kiali HTTP 200 | [eft-05](evidencias-eft/eft-05-produccion-istio-prometheus-kiali.jpg) |

Versiones publicadas como tags SemVer: `v1.0.0` … `v1.4.0` y `v1.4.1` (release en GitHub).

## 6. Uso de inteligencia artificial

Se utilizó *Claude Opus 5.5* (Anthropic, 2026) como apoyo para construir los nuevos jobs del pipeline, el
script de pruebas de aceptación y redactar esta documentación técnica. Todo el contenido fue revisado por la
autora. Las conclusiones, justificaciones técnicas y la reflexión personal se escriben sin IA, según la pauta.

- Anthropic. (2026). *Claude Opus 5.5* (versión de diciembre) [Modelo Grande de Lenguaje]. <https://claude.ai/>
- Bibliotecas Duoc UC. (2025). *Uso ético de la inteligencia artificial: cita y referencia en APA*. <https://bibliotecas.duoc.cl/ia>

## 7. Conclusiones y reflexión personal

Lo principal que aprendí en este ramo es que programar es solo una parte del proceso. Pasé de preocuparme únicamente de que el código funcionara en mi entorno local, a entender la importancia de automatizar pruebas, contenedores y despliegues para entregar software confiable y sin errores manuales. Me llevo una visión clara de cómo conectar el desarrollo con las operaciones para trabajar de forma más ordenada y eficiente.
