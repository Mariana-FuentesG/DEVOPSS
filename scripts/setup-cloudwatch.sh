#!/usr/bin/env bash
# Observabilidad en Amazon CloudWatch para el microservicio Pagos (EP3).
#  - Container Insights (add-on amazon-cloudwatch-observability): CPU, memoria, pods y logs.
#  - Filtros de métricas sobre los logs: errores de aplicación y respuestas 5xx (access log de Istio).
#  - Alarma de disponibilidad y dashboard personalizado.
set -euo pipefail

CLUSTER="${CLUSTER:-pagos-eks}"
AWS_REGION="${AWS_REGION:-us-east-1}"
LOG_GROUP="/aws/containerinsights/${CLUSTER}/application"

echo "==> Add-on amazon-cloudwatch-observability (Container Insights + Fluent Bit)"
if ! aws eks describe-addon --cluster-name "${CLUSTER}" --addon-name amazon-cloudwatch-observability >/dev/null 2>&1; then
  aws eks create-addon --cluster-name "${CLUSTER}" --addon-name amazon-cloudwatch-observability
fi
aws eks wait addon-active --cluster-name "${CLUSTER}" --addon-name amazon-cloudwatch-observability || true

echo "==> Grupo de logs y filtros de métricas"
aws logs create-log-group --log-group-name "${LOG_GROUP}" 2>/dev/null || true
aws logs put-retention-policy --log-group-name "${LOG_GROUP}" --retention-in-days 7
aws logs put-metric-filter --log-group-name "${LOG_GROUP}" \
  --filter-name pagos-errores-aplicacion \
  --filter-pattern '{ $.kubernetes.namespace_name = "pagos" && $.kubernetes.container_name = "pagos-svc" && $.log = "* ERROR *" }' \
  --metric-transformations metricName=ErroresAplicacion,metricNamespace=Pagos/App,metricValue=1,defaultValue=0
aws logs put-metric-filter --log-group-name "${LOG_GROUP}" \
  --filter-name pagos-respuestas-5xx \
  --filter-pattern '{ $.kubernetes.namespace_name = "pagos" && $.kubernetes.container_name = "istio-proxy" && $.log = "*HTTP/1.1\" 5*" }' \
  --metric-transformations metricName=RespuestasHttp5xx,metricNamespace=Pagos/App,metricValue=1,defaultValue=0

echo "==> Tópico SNS y alarma de disponibilidad"
TOPIC_ARN=$(aws sns create-topic --name pagos-alertas --query TopicArn --output text)
aws cloudwatch put-metric-alarm \
  --alarm-name pagos-svc-sin-pods-disponibles \
  --alarm-description "Pagos: menos de 1 pod en ejecución en el namespace pagos" \
  --namespace ContainerInsights --metric-name service_number_of_running_pods \
  --dimensions Name=ClusterName,Value="${CLUSTER}" Name=Namespace,Value=pagos Name=Service,Value=pagos-svc \
  --statistic Minimum --period 60 --evaluation-periods 2 --threshold 1 \
  --comparison-operator LessThanThreshold --treat-missing-data breaching \
  --alarm-actions "${TOPIC_ARN}" --ok-actions "${TOPIC_ARN}"
aws cloudwatch put-metric-alarm \
  --alarm-name pagos-svc-errores-5xx \
  --alarm-description "Pagos: 5 o más respuestas HTTP 5xx en 5 minutos" \
  --namespace Pagos/App --metric-name RespuestasHttp5xx \
  --statistic Sum --period 300 --evaluation-periods 1 --threshold 5 \
  --comparison-operator GreaterThanOrEqualToThreshold --treat-missing-data notBreaching \
  --alarm-actions "${TOPIC_ARN}"

echo "==> Dashboard personalizado pagos-observabilidad"
sed -e "s/__CLUSTER__/${CLUSTER}/g" -e "s/__REGION__/${AWS_REGION}/g" monitoring/cloudwatch-dashboard.json > /tmp/dashboard.json
aws cloudwatch put-dashboard --dashboard-name pagos-observabilidad --dashboard-body file:///tmp/dashboard.json
echo "Dashboard: https://${AWS_REGION}.console.aws.amazon.com/cloudwatch/home?region=${AWS_REGION}#dashboards/dashboard/pagos-observabilidad"
