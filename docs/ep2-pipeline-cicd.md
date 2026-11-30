# EP2 — Pipeline CI/CD con contenedores, seguridad y orquestación

Documento de la Evaluación Parcial 2 (DOY0101). Describe el pipeline de GitHub Actions del
microservicio **Pagos**: contenedores, pruebas automatizadas, seguridad con bloqueo,
despliegue automático trazable y orquestación.

## 1. Mapa de la pauta

| IE | Qué se exige | Dónde está |
| --- | --- | --- |
| IE1 | Contenedores eficaces e imágenes optimizadas | [`Dockerfile`](../Dockerfile), [`.dockerignore`](../.dockerignore), job `docker` |
| IE2 | Pruebas automatizadas de casos críticos que corren OK en el pipeline | `src/test`, JaCoCo 100%, jobs `calidad` y `test` |
| IE3 | Escalabilidad y seguridad; análisis con bloqueo si falla | [`dependabot.yml`](../.github/dependabot.yml), Snyk, SonarCloud, Trivy, [`.snyk`](../.snyk), réplicas/límites |
| IE4 | Despliegue automático completo y trazable en entorno cloud simulado | job `deploy` (Docker Swarm en el runner), tag = SHA |
| IE5 | Orquestación eficiente y escalable | [`docker-compose.yml`](../docker-compose.yml), [`k8s/`](../k8s), job `kubernetes` |

## 2. Etapas del pipeline

Archivo: [`.github/workflows/ci.yml`](../.github/workflows/ci.yml). Se ejecuta en push y Pull Request
sobre `main` y `develop`. Cada etapa usa `needs`: si una falla, las siguientes no se ejecutan.

```mermaid
flowchart LR
    A[calidad<br/>Checkstyle · PMD · SpotBugs] --> B[test<br/>JUnit · MockMvc · Cucumber · JaCoCo 100%]
    B --> C[seguridad<br/>Snyk]
    B --> D[sonarqube<br/>Quality Gate]
    C --> E[docker<br/>build · no root · Trivy · smoke test]
    D --> E
    E --> F[deploy<br/>Docker Swarm 2 réplicas]
    E --> G[kubernetes<br/>kind · rollout · auto-reparación]
```

| Job | Herramientas | Bloquea si… |
| --- | --- | --- |
| `calidad` | Checkstyle, PMD, SpotBugs | hay violaciones de estilo, *code smells* o bugs potenciales |
| `test` | JUnit 5, Mockito, MockMvc, Cucumber, JaCoCo | falla una prueba o la cobertura de líneas baja de 100% |
| `seguridad` | Snyk CLI | hay vulnerabilidades **altas o críticas** en dependencias, o falta `SNYK_TOKEN` |
| `sonarqube` | SonarCloud | el **Quality Gate** falla (`sonar.qualitygate.wait=true`), o falta `SONAR_TOKEN` |
| `docker` | Docker Buildx, Trivy | la imagen corre como root, no tiene HEALTHCHECK, Trivy encuentra CVE **CRITICAL/HIGH** con parche o el contenedor no queda *healthy* |
| `deploy` | Docker Swarm | no se alcanzan 2/2 réplicas sanas o la API no responde |
| `kubernetes` | kind, kubectl | el *rollout* no termina o un pod eliminado no se recrea |

## 3. IE1 — Contenedor optimizado

- **Multi-stage:** la etapa `build` (Maven + JDK 25) compila el JAR; la imagen final solo lleva el **JRE 25 sobre Alpine** y el JAR.
- **Usuario no root** con UID numérico `10001` (permite a Kubernetes verificar `runAsNonRoot`).
- **HEALTHCHECK** sobre `/actuator/health` y `-XX:MaxRAMPercentage=75.0` para respetar el límite de memoria del contenedor.
- **`.dockerignore`:** solo `pom.xml` y `src/` entran al contexto de build (sin `.git`, docs ni secretos).
- El job `docker` verifica usuario, HEALTHCHECK y hace una prueba de humo del contenedor.

## 4. IE2 — Pruebas automatizadas

| Tipo | Archivo | Casos críticos cubiertos |
| --- | --- | --- |
| Unitarias (servicio) | `PagoServiceTest` | crear, listar, buscar, actualizar y eliminar; pago inexistente |
| Controlador (MockMvc) | `PagoControllerTest` | códigos 200/201/204/400/404 y validaciones de entrada |
| Configuración | `OpenApiConfigTest` | metadatos de la documentación OpenAPI |
| BDD (Cucumber) | `src/test/resources/cucumber/pagos.feature` | ciclo de vida completo de un pago contra la API real |

**JaCoCo** exige 100% de cobertura de líneas (`jacoco:check`); el porcentaje se publica en el resumen
de cada ejecución y los reportes (Surefire, JaCoCo, Cucumber) quedan como artefacto `reportes-calidad`.

## 5. IE3 — Seguridad, escalabilidad y política de bloqueo

**Dependabot** revisa semanalmente Maven, la imagen base de Docker y las GitHub Actions, y abre PRs hacia `develop`.

**Política de bloqueo:**

1. Ninguna compuerta usa `continue-on-error`: un fallo detiene el pipeline.
2. Snyk bloquea con severidad `high` o superior; Trivy bloquea `CRITICAL`/`HIGH` con parche disponible.
3. SonarCloud bloquea si el Quality Gate falla en código nuevo (seguridad, confiabilidad y mantenibilidad A, hotspots revisados 100%, duplicación ≤ 3%). Se exige en todos los PR y en `main` (el plan gratuito no analiza otras ramas; el código llega a `develop` solo por PR).
4. Si falta un token de análisis, el job falla: la seguridad no es opcional.
5. **Excepciones:** solo para vulnerabilidades **sin versión corregida**, en [`.snyk`](../.snyk), con justificación y **fecha de vencimiento**. Hoy existe una: XXE en `jaxb-core 4.0.9` (transitiva de Hibernate, el servicio no procesa XML), vence el 31-01-2027.

**Demostración del bloqueo** ([PR #14](https://github.com/Mariana-FuentesG/DEVOPSS/pull/14), cerrado sin mergear): se agregó `log4j-core 2.14.1`
(Log4Shell, CVE-2021-44228). Snyk encontró 5 vulnerabilidades (1 crítica de RCE) y falló;
`docker`, `deploy` y `kubernetes` quedaron en *skipped* ([ejecución](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46197695902)).

**Escalabilidad:** 2 réplicas, límites de 0,5 CPU / 512 MB y reservas de 0,25 CPU / 256 MB por réplica
(Compose/Swarm); en Kubernetes `requests`/`limits` y un **HPA** de 2 a 4 réplicas al 70% de CPU.

## 6. IE4 — Despliegue automático y trazabilidad

El job `deploy` corre solo si `calidad`, `test`, `seguridad`, `sonarqube` y `docker` pasaron:

1. Construye la imagen `pagos-svc:<SHA del commit>` con la etiqueta OCI `org.opencontainers.image.revision=<SHA>`.
2. Inicializa **Docker Swarm** en el runner de GitHub (entorno cloud simulado) y despliega con `docker stack deploy`.
3. Espera **2/2 réplicas sanas** y verifica `/actuator/health` en cada réplica, crea y lista un pago.
4. Escribe en el resumen de la ejecución el commit, la imagen, la revisión y el estado de las réplicas.

**Trazabilidad:** commit → PR → ejecución de Actions → imagen con el mismo SHA → réplicas desplegadas.
Las versiones publicadas en `main` se etiquetan con SemVer y se registran en el [`CHANGELOG`](../CHANGELOG.md).

## 7. IE5 — Orquestación

| Opción | Archivo | Qué aporta |
| --- | --- | --- |
| Docker Compose / Swarm | `docker-compose.yml` | 2 réplicas, `restart_policy`, rolling update `start-first` con rollback automático, healthcheck, límites |
| Kubernetes | `k8s/deployment.yaml`, `service.yaml`, `hpa.yaml` | 2 réplicas, `RollingUpdate` sin indisponibilidad, probes de *liveness*/*readiness*, contexto no root sin privilegios, HPA 2–4 |

El job `kubernetes` crea un clúster **kind** efímero, aplica los manifiestos, espera el rollout,
prueba el Service y **elimina un pod** para comprobar que Kubernetes lo recrea (auto-reparación).

## 8. Trazabilidad de la EP2

| PR | Rama | Aporte |
| --- | --- | --- |
| [#10](https://github.com/Mariana-FuentesG/DEVOPSS/pull/10) | `feature/contenedor-docker` | Dockerfile multi-stage, Actuator, job `docker` |
| [#11](https://github.com/Mariana-FuentesG/DEVOPSS/pull/11) | `feature/calidad-cobertura` | Checkstyle, PMD, SpotBugs, JaCoCo 100% |
| [#12](https://github.com/Mariana-FuentesG/DEVOPSS/pull/12) | `feature/despliegue-orquestacion` | Compose/Swarm, manifiestos k8s, jobs `deploy` y `kubernetes` |
| [#13](https://github.com/Mariana-FuentesG/DEVOPSS/pull/13) | `feature/seguridad-pipeline` | Dependabot, Snyk, SonarCloud, Trivy, política `.snyk` |
| [#14](https://github.com/Mariana-FuentesG/DEVOPSS/pull/14) | `demo/bloqueo-seguridad` | Demostración del bloqueo (cerrado sin mergear) |
| [#15](https://github.com/Mariana-FuentesG/DEVOPSS/pull/15) | `feature/sonar-por-rama` | Quality Gate en PR y `main` |

Pipeline completo en verde en `develop`: [ejecución](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46200626745).

## 9. Secrets necesarios

| Nombre | Tipo | Uso |
| --- | --- | --- |
| `SONAR_TOKEN` | Secret | Análisis y Quality Gate en SonarCloud |
| `SNYK_TOKEN` | Secret | Análisis de dependencias con Snyk |
| `SONAR_ORGANIZATION` / `SONAR_PROJECT_KEY` | Variables (opcionales) | Por defecto `mariana-fuentesg` / `Mariana-FuentesG_DEVOPSS` |

## 10. Uso de inteligencia artificial

Se utilizó *Claude Opus 5.5* (Anthropic, 2026) como apoyo para construir el pipeline, los manifiestos
y redactar esta documentación técnica. El contenido fue revisado por la autora. Las conclusiones y la
reflexión personal se escribieron sin IA, según la pauta.

- Anthropic. (2026). *Claude Opus 5.5* (versión de noviembre) [Modelo Grande de Lenguaje]. <https://claude.ai/>
- Bibliotecas Duoc UC. (2025). *Uso ético de la inteligencia artificial: cita y referencia en APA*. <https://bibliotecas.duoc.cl/ia>

## 11. Conclusiones y reflexión personal

Antes de esta etapa sabía teóricamente qué eran los contenedores, sin embargo no sabía utilizarlos ni integrarlos dentro de un flujo automatizado. Con el desarrollo del pipeline aprendí a construir imágenes más livianas y seguras usando Docker multi-stage con usuario no root, además de implementar una política de bloqueo donde el flujo se detiene por completo si falla alguna compuerta de calidad o seguridad como JaCoCo, SonarCloud o Snyk. Un caso concreto que me permitió comprobar esto en la práctica fue el PR #14, donde se agregó la vulnerabilidad Log4Shell a propósito y el pipeline detuvo el proceso de inmediato antes de llegar a construir la imagen. También pude observar cómo Kubernetes rechazó inicialmente la imagen por el usuario no root, lo que obligó a ajustarlo a un UID numérico para lograr el despliegue.

Decidí rehacer todo el proyecto desde cero para comprender cada paso en profundidad. De esta forma, me encargué personalmente de crear y configurar las cuentas de SonarCloud y Snyk, cargar los secrets en el repositorio y revisar cada reporte para asegurar que el Quality Gate y los análisis de seguridad se cumplieran. Automatizar tanto la calidad como la seguridad directamente en el pipeline es fundamental porque evita depender de revisiones manuales al final del desarrollo, garantizando que ningún fallo crítico llegue a producción.
