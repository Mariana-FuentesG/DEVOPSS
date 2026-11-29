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

Ejecución de referencia: [run 46212149719](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46212149719) — despliegue en **240 s**, cobertura **100%**, smoke test OK.

> **Credenciales:** el Learner Lab entrega credenciales temporales (≈4 h). Antes de desplegar se actualizan los
> secrets `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` y `AWS_SESSION_TOKEN`; si están vencidas, el job falla con un mensaje explícito.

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
| Actualización de dependencias | Dependabot (PRs #20–#28) | OWASP A06 | PR automático |
| Revisión y checks antes de integrar | **Protección de ramas** en `main` y `develop` | ISO/IEC 27001 A.8.32 | Merge bloqueado |

### 5.1 Protección de ramas

<!-- Completar con la captura del ruleset una vez configurado en Settings → Rules → Rulesets -->

Ruleset **Proteccion main y develop (EP3 IE5)** sobre `main` y `develop`: Pull Request obligatorio con
1 aprobación, conversaciones resueltas, status checks obligatorios (auditoría, calidad, pruebas, Snyk, SonarCloud
y Docker/Trivy), bloqueo de force push y de borrado.

## 6. Freno automático ante fallas críticas (IE6)

| Caso | PR | Qué se introdujo | Qué falló | Qué no se ejecutó |
| --- | --- | --- | --- | --- |
| Seguridad (EP3) | [#31](https://github.com/Mariana-FuentesG/DEVOPSS/pull/31) | Clave AWS y API key **ficticias** en `integracion-pagos.properties` | `Auditoría de cumplimiento` ([ejecución](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46213625523)) | Docker/Trivy, Swarm, kind y **EKS** |
| Calidad (EP3) | [#32](https://github.com/Mariana-FuentesG/DEVOPSS/pull/32) | Método `contarPorEstado` sin pruebas | `Pruebas y cobertura` (JaCoCo < 100%) ([ejecución](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46213629076)) | Snyk, SonarCloud, Docker y todos los despliegues |
| Seguridad (EP2) | [#14](https://github.com/Mariana-FuentesG/DEVOPSS/pull/14) | `log4j-core 2.14.1` (Log4Shell) | `Seguridad de dependencias (Snyk)` | Docker y despliegues |

Los tres PR se cerraron sin mergear: el entorno productivo en AWS nunca recibió el cambio defectuoso.

## 7. Trazabilidad de la EP3

| PR | Rama | Aporte |
| --- | --- | --- |
| [#29](https://github.com/Mariana-FuentesG/DEVOPSS/pull/29) | `feature/despliegue-eks` | Despliegue en EKS, Istio/Kiali/Prometheus/Grafana, CloudWatch y dashboard |
| [#30](https://github.com/Mariana-FuentesG/DEVOPSS/pull/30) | `feature/auditoria-cumplimiento` | Auditoría automática de cumplimiento |
| [#31](https://github.com/Mariana-FuentesG/DEVOPSS/pull/31), [#32](https://github.com/Mariana-FuentesG/DEVOPSS/pull/32) | `demo/*` | Demostraciones del freno (cerrados sin mergear) |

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

<!-- ✍️ Escribir con tus propias palabras, sin IA: qué aprendiste y cuál fue tu contribución. -->

_Pendiente: reflexión personal._
