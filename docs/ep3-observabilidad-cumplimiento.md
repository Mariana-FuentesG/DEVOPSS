# EP3 — Observabilidad, entornos reales en la nube y cumplimiento

Documento de la Evaluación Parcial 3 (DOY0101). Describe cómo el pipeline del microservicio **Pagos**
despliega en **Amazon EKS**, cómo se monitorea con **Istio, Prometheus, Kiali, Grafana y Amazon CloudWatch**
(contenidos de las clases 3.1.1 y 3.2.1), el **dashboard** de métricas clave, las **políticas de cumplimiento**
y el **freno automático** del pipeline ante fallas críticas.

## 1. Mapa de la pauta

| IE | Qué se exige | Evidencia |
| --- | --- | --- |
| IE1 (20%) | Monitoreo y logs del microservicio | Container Insights + CloudWatch Logs, filtros de métricas y alarmas; Istio + Prometheus + Kiali + Grafana (sección 3) |
| IE2 (20%) | Despliegue automatizado en Kubernetes en la nube con monitoreo | Job `deploy-eks`: ECR → EKS con Istio (sección 2) |
| IE3 (10%) | Dashboard con tiempo de despliegue, cobertura, CPU/memoria, errores y disponibilidad | Dashboard CloudWatch **pagos-observabilidad** (sección 4) |
| IE4 (10%) | Documentación del pipeline y su impacto | Este documento + [EP1](ep1-flujo-devops.md) + [EP2](ep2-pipeline-cicd.md) |
| IE5 (20%) | Políticas de cumplimiento aplicadas automáticamente | Auditoría, Quality Gate, Snyk, Trivy, Dependabot y protección de ramas (sección 5) |
| IE6 (20%) | El pipeline se detiene ante fallas críticas | PR #31 (seguridad) y PR #32 (calidad) (sección 6) |

## 2. Despliegue en la nube: Amazon EKS (IE2)

```mermaid
flowchart LR
    A[auditoria] --> E
    B[calidad] --> C[test<br/>JaCoCo 100%] --> D1[seguridad<br/>Snyk] --> E[docker<br/>Trivy]
    C --> D2[sonarqube<br/>Quality Gate] --> E
    E --> F[deploy<br/>Swarm]
    E --> G[kubernetes<br/>kind]
    E --> H[deploy-eks<br/>AWS]
    H --> I[(ECR)]
    H --> J[EKS pagos-eks<br/>Istio · Prometheus · Kiali · Grafana]
    H --> K[CloudWatch<br/>métricas · logs · alarmas · dashboard]
```

| Elemento | Configuración |
| --- | --- |
| Clúster | **pagos-eks** (us-east-1), creado en el AWS Academy Learner Lab con `LabRole`; node group `ng-pagos` de 2 × `t3.medium` (1–3 nodos) |
| Registro de imágenes | **Amazon ECR** `pagos-svc`, tag = **SHA del commit**, escaneo al subir |
| Namespace | `pagos` con `istio-injection=enabled` (sidecar Envoy en cada pod) |
| Workload | [`k8s/deployment.yaml`](../k8s/deployment.yaml): 2 réplicas, rolling update sin caída, probes, límites, no root, anotaciones de Prometheus |
| Escalado | [`k8s/hpa.yaml`](../k8s/hpa.yaml) 2–4 réplicas al 70% de CPU (con metrics-server) |
| Exposición | [`k8s/eks/service-lb.yaml`](../k8s/eks/service-lb.yaml) (LoadBalancer de AWS) |
| Automatización | [`scripts/deploy-eks.sh`](../scripts/deploy-eks.sh), [`scripts/setup-cloudwatch.sh`](../scripts/setup-cloudwatch.sh) y [`scripts/verificar-eks.sh`](../scripts/verificar-eks.sh) |

El job `deploy-eks` corre en cada push a `main` (y manualmente) **solo si todas las compuertas pasaron**:
verifica las credenciales del Learner Lab → publica la imagen en ECR → instala/actualiza Istio y los addons →
aplica los manifiestos y espera el rollout → configura CloudWatch → verifica `/actuator/health` por el
LoadBalancer y genera tráfico → publica las métricas del pipeline. La trazabilidad queda en el resumen de la
ejecución (commit, imagen, tiempo, cobertura, URLs) y en la anotación `kubernetes.io/change-cause` del Deployment.

Ejecuciones de referencia: [run 46212149719](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46212149719) (240 s) y
[run 46275382538](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46275382538) (release 1.3.2, todos los jobs en verde).

![Pipeline de main con todos los jobs en verde, incluido el despliegue en EKS](evidencias-ep3/pipeline_main_verde.png)

![Resumen del despliegue: commit, imagen ECR, tiempo de despliegue (256 s), cobertura (100%) y URLs](evidencias-ep3/resumen_despliegue_eks.png)

![Clúster pagos-eks activo con 2 nodos](evidencias-ep3/eks_cluster_nodos.png)

![Nodos Ready, pods 2/2 (app + sidecar de Istio), LoadBalancer y HPA](evidencias-ep3/eks_pods.png)

![Imágenes en Amazon ECR etiquetadas con el SHA del commit](evidencias-ep3/ecr_imagen_sha.png)

![Repositorio ECR con cifrado AES-256 y escaneo al subir](evidencias-ep3/ecr_repositorio.png)

![Microservicio respondiendo por el LoadBalancer de AWS](evidencias-ep3/app_publica.png)

> **Operación con el Learner Lab:** las credenciales son temporales (≈4 h). Antes de desplegar se actualizan los
> secrets `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` y `AWS_SESSION_TOKEN`; si están vencidas o canceladas, el job
> falla al inicio con un mensaje explícito (PR #36). Además, si el node group reemplaza instancias mientras el Lab
> está detenido, éstas no logran registrarse en el clúster; `deploy-eks.sh` lo detecta, las reemplaza y espera nodos
> `Ready` antes de desplegar (PR #39).

## 3. Monitoreo y logging (IE1)

| Pilar | Herramienta | Qué entrega |
| --- | --- | --- |
| Métricas de infraestructura | **CloudWatch Container Insights** (add-on `amazon-cloudwatch-observability`) | CPU, memoria, reinicios y pods en ejecución por pod/servicio |
| Logs | **CloudWatch Logs** (Fluent Bit) — grupo `/aws/containerinsights/pagos-eks/application` | Logs de la aplicación y del sidecar de Istio (access log), retención 7 días |
| Métricas desde logs | **Filtros de métricas** | `Pagos/App ErroresAplicacion` (líneas ERROR) y `Pagos/App RespuestasHttp5xx` (access log de Istio) |
| Métricas de la aplicación | **Micrometer + Prometheus** (`/actuator/prometheus`) | Peticiones HTTP, latencias, JVM |
| Malla de servicios | **Istio + Kiali** (clase 3.2.1) | Grafo de tráfico, tasa de errores, latencia y mTLS; Kiali expuesto en el puerto 20001 |
| Visualización | **Grafana** (addon de Istio) | Dashboards de Istio sobre Prometheus |
| Alertas | **CloudWatch Alarms + SNS** (`pagos-alertas`) | `pagos-svc-sin-pods-disponibles` (menos de 1 pod) y `pagos-svc-errores-5xx` (≥ 5 en 5 min) |

![Container Insights: clúster sano, 20/20 pods listos, 2 nodos y sin alarmas](evidencias-ep3/container_insights_resumen.png)

![Container Insights: CPU, memoria, red, disco y número de nodos del clúster](evidencias-ep3/container_insights.png)

![CloudWatch Logs Insights: logs centralizados con los access logs de la API (200, 201, 404)](evidencias-ep3/cloudwatch_logs.png)

![Alarmas de CloudWatch en estado CORRECTO](evidencias-ep3/cloudwatch_alarmas.png)

![Kiali: estado de salud por namespace](evidencias-ep3/kiali_overview.png)

![Kiali: grafo de tráfico del namespace pagos con tasa de éxito y error](evidencias-ep3/kiali_grafo.png)

![Grafana: Istio Service Dashboard de pagos-svc (tasa de éxito, latencias P50/P90/P99 y respuestas por código)](evidencias-ep3/grafana_istio.png)

### 3.1 Decisión tomada a partir del monitoreo

1. El dashboard mostró más de 100 **respuestas 5xx** y la alarma `pagos-svc-errores-5xx` se activó.
2. En **CloudWatch Logs** el access log del sidecar de Istio mostró que no eran errores de la API sino
   `POST /v1/traces → 500`: el add-on `amazon-cloudwatch-observability` había inyectado automáticamente un agente
   OpenTelemetry (*Application Signals*) cuyas trazas el Learner Lab rechaza. Kiali mostraba la misma llamada
   saliente hacia `cloudwatch-agent`.
3. **Decisión:** desactivar la inyección en el Deployment (`instrumentation.opentelemetry.io/inject-java: "false"`, PR #40);
   las métricas de la aplicación siguen disponibles por Prometheus/Micrometer e Istio.
4. Tras el redespliegue (versión 1.3.2) la alarma volvió a **CORRECTO** (15:21 UTC).

## 4. Dashboard de métricas clave (IE3)

Dashboard **pagos-observabilidad** (definido como código en [`monitoring/cloudwatch-dashboard.json`](../monitoring/cloudwatch-dashboard.json)
y actualizado por el pipeline en cada despliegue):

| Panel | Métrica | Origen |
| --- | --- | --- |
| Tiempo de despliegue | `Pagos/CICD DeployDurationSeconds` | Pipeline (`put-metric-data`) |
| Cobertura de pruebas | `Pagos/CICD TestCoveragePercent` | Reporte JaCoCo del job `test` |
| Despliegues exitosos | `Pagos/CICD DeploymentSucceeded` | Pipeline |
| Disponibilidad | `service_number_of_running_pods` + `Pagos/CICD SmokeTestOK` | Container Insights + verificación post-despliegue |
| Uso de CPU / memoria | `pod_cpu_utilization`, `pod_memory_utilization` | Container Insights |
| Errores | `ErroresAplicacion`, `RespuestasHttp5xx`, reinicios | Filtros de métricas + Container Insights |
| Logs | Consulta de Logs Insights del namespace `pagos` | CloudWatch Logs |

![Dashboard pagos-observabilidad en CloudWatch](evidencias-ep3/dashboard_cloudwatch.png)

**Decisiones que habilita:**

| Señal | Decisión |
| --- | --- |
| Sube el tiempo de despliegue | Revisar etapas lentas del pipeline (caché, tamaño de imagen) |
| Cobertura baja de 100% | El pipeline ya bloquea; se agregan pruebas antes de integrar |
| CPU sostenida > 70% | El HPA escala; si llega al máximo, aumentar `maxReplicas` o nodos |
| Memoria cerca del límite | Ajustar `limits` o `MaxRAMPercentage` |
| Aumentan 5xx tras un despliegue | Rollback con `kubectl rollout undo` al SHA anterior (trazable en ECR) |
| Pods en ejecución < 1 | La alarma notifica por SNS; revisar eventos y logs del pod |

## 5. Políticas de cumplimiento (IE5)

| Política | Herramienta | Norma / buena práctica | Acción si falla |
| --- | --- | --- | --- |
| Sin secretos en el código; sin `.env`/`.pem`/`.key` versionados | [`audit/auditoria.sh`](../audit/auditoria.sh) | OWASP Top 10 A02, ISO/IEC 27001 A.8.12 | Bloquea el pipeline |
| Imagen no root, HEALTHCHECK, base con versión fija | `auditoria.sh` | CIS Docker Benchmark 4.1 / 4.6 | Bloquea |
| Pods no root, sin escalamiento de privilegios, límites y probes, sin `latest` | `auditoria.sh` | Kubernetes Pod Security Standards | Bloquea |
| Gobernanza: sin `continue-on-error`, umbrales activos, Dependabot | `auditoria.sh` | ISO/IEC 27001 A.8.32 (gestión de cambios) | Bloquea |
| Calidad del código nuevo | SonarCloud Quality Gate | ISO/IEC 25010 | Bloquea |
| Vulnerabilidades en dependencias (alta/crítica) | Snyk + política `.snyk` con vencimiento | OWASP A06 | Bloquea |
| Vulnerabilidades en la imagen (CRITICAL/HIGH) | Trivy | OWASP A06 | Bloquea |
| Actualización de dependencias | Dependabot (PRs #20–#28) | OWASP A06 | PR automático, validado por todo el pipeline |
| Revisión y checks antes de integrar | **Protección de ramas** en `main` y `develop` | ISO/IEC 27001 A.8.32 | Merge bloqueado |

![Resultado de la auditoría: 16 reglas aprobadas](evidencias-ep3/auditoria_resumen.png)

![Pull Requests automáticos de Dependabot validados por el pipeline](evidencias-ep3/dependabot_prs.png)

Los PR de Dependabot se ejecutan sin acceso a los secrets del repositorio (medida de seguridad de GitHub); por eso
`SNYK_TOKEN` y `SONAR_TOKEN` también se cargaron como *Dependabot secrets*, y así cada actualización pasa por los
mismos análisis de seguridad y calidad antes de poder integrarse.

### 5.1 Protección de ramas

Ruleset **Proteccion main y develop (EP3 IE5)** (activo, sin excepciones) sobre `main` y `develop`:

| Regla | Configuración | Qué asegura |
| --- | --- | --- |
| Require a pull request before merging | PR obligatorio, conversaciones resueltas, **0 aprobaciones** | Ningún cambio llega a las ramas protegidas sin pasar por un PR trazable |
| Require status checks to pass | Auditoría, Calidad, Pruebas y cobertura, Snyk, SonarCloud y Docker/Trivy | El merge queda bloqueado si falla cualquier compuerta |
| Block force pushes | Activado | No se reescribe el historial |
| Restrict deletions | Activado | No se pueden borrar `main` ni `develop` |

**Por qué 0 aprobaciones:** el proyecto se desarrolló de forma individual y GitHub no permite aprobar un PR propio;
exigir 1 aprobación bloquearía toda integración. La revisión humana se reemplaza por las 6 compuertas automáticas
obligatorias. En un equipo la regla se ajustaría a 1 aprobación.

![Ruleset de protección de ramas activo](evidencias-ep3/branch_protection.png)

![Status checks obligatorios del ruleset](evidencias-ep3/branch_protection_checks.png)

## 6. Freno automático ante fallas críticas (IE6)

| Caso | PR | Qué se introdujo | Qué falló | Qué no se ejecutó |
| --- | --- | --- | --- | --- |
| Seguridad (EP3) | [#31](https://github.com/Mariana-FuentesG/DEVOPSS/pull/31) | Clave AWS y API key **ficticias** en `integracion-pagos.properties` | `Auditoría de cumplimiento` ([ejecución](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46213625523)) | Docker/Trivy, Swarm, kind y **EKS** |
| Calidad (EP3) | [#32](https://github.com/Mariana-FuentesG/DEVOPSS/pull/32) | Método `contarPorEstado` sin pruebas | `Pruebas y cobertura` (JaCoCo < 100%) ([ejecución](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46213629076)) | Snyk, SonarCloud, Docker y todos los despliegues |
| Seguridad (EP2) | [#14](https://github.com/Mariana-FuentesG/DEVOPSS/pull/14) | `log4j-core 2.14.1` (Log4Shell) | `Seguridad de dependencias (Snyk)` | Docker y despliegues |

Los tres PR se cerraron sin mergear: el entorno productivo en AWS nunca recibió el cambio defectuoso.

![Freno por seguridad: la auditoría detecta las credenciales y Docker, Swarm, kind y EKS no se ejecutan](evidencias-ep3/freno_seguridad.png)

![Freno por calidad: falla la cobertura y todas las etapas siguientes quedan en skipped](evidencias-ep3/freno_calidad.png)

## 7. Trazabilidad de la EP3

| PR | Rama | Aporte |
| --- | --- | --- |
| [#29](https://github.com/Mariana-FuentesG/DEVOPSS/pull/29) | `feature/despliegue-eks` | Despliegue en EKS, Istio/Kiali/Prometheus/Grafana, CloudWatch y dashboard |
| [#30](https://github.com/Mariana-FuentesG/DEVOPSS/pull/30) | `feature/auditoria-cumplimiento` | Auditoría automática de cumplimiento |
| [#31](https://github.com/Mariana-FuentesG/DEVOPSS/pull/31), [#32](https://github.com/Mariana-FuentesG/DEVOPSS/pull/32) | `demo/*` | Demostraciones del freno (cerrados sin mergear) |
| [#36](https://github.com/Mariana-FuentesG/DEVOPSS/pull/36) | `fix/verificar-credenciales-aws` | Detección temprana de credenciales del Lab vencidas |
| [#39](https://github.com/Mariana-FuentesG/DEVOPSS/pull/39) | `fix/nodos-learner-lab` | Recuperación de nodos tras reiniciar el Lab; versión fija del plugin de Sonar |
| [#40](https://github.com/Mariana-FuentesG/DEVOPSS/pull/40) | `fix/telemetria-otel` | Eliminación de 5xx falsos detectados por el monitoreo |

## 8. Costos y limpieza

El clúster consume saldo del Learner Lab aunque el laboratorio esté detenido (plano de control ≈ USD 0,10/h).
Al finalizar la evaluación: `aws eks delete-nodegroup --cluster-name pagos-eks --nodegroup-name ng-pagos`,
luego `aws eks delete-cluster --name pagos-eks`, y eliminar los LoadBalancer y el repositorio ECR.

## 9. Uso de inteligencia artificial

Se utilizó *Claude Opus 5.5* (Anthropic, 2026) como apoyo para construir el despliegue en EKS, los scripts de
observabilidad y auditoría, y redactar esta documentación técnica. El contenido fue revisado por la autora.
Las conclusiones y la reflexión personal se escribieron sin IA, según la pauta.

- Anthropic. (2026). *Claude Opus 5.5* (versión de noviembre) [Modelo Grande de Lenguaje]. <https://claude.ai/>
- Bibliotecas Duoc UC. (2025). *Uso ético de la inteligencia artificial: cita y referencia en APA*. <https://bibliotecas.duoc.cl/ia>

## 10. Conclusiones y reflexión personal

Antes de esta etapa solo comprobaba si una aplicación funcionaba viendo si respondía en local, sin haber trabajado nunca en una nube real. Con este proyecto aprendí a desplegar en un clúster real de EKS y a observar el servicio por dentro mediante métricas, logs y trazas en CloudWatch, Kiali y Grafana. También comprendí cómo aplicar políticas de cumplimiento automáticas mediante auditorías, protección de ramas y frenos en el pipeline. Un caso concreto que me tocó resolver fue detectar errores 5xx en el dashboard y la alarma; al revisar los logs y Kiali descubrí que venían de la telemetría automática y no de la API, por lo que al corregirlo la alarma volvió a estado correcto.

Decidí rehacer todo el proyecto desde cero para entender cada paso por mí misma. En esta fase elegí trabajar sobre AWS por lo visto en clases, operé el Learner Lab actualizando las credenciales, configuré la protección de ramas y recopilé las 21 evidencias del sistema. La observabilidad me deja una base clave para trabajar en sistemas reales, permitiéndome diagnosticar problemas con datos concretos y no a ciegas.
