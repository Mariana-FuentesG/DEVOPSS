#!/usr/bin/env bash
# Verificación post-despliegue en EKS y generación de tráfico de prueba (EP3).
# El LoadBalancer de AWS expone HTTP sin TLS: el Learner Lab no permite dominio propio
# ni certificados de ACM. Es un entorno académico sin datos reales (riesgo aceptado y documentado).
set -euo pipefail

HOST=""
for i in $(seq 1 40); do
  HOST=$(kubectl get svc pagos-svc-public -n pagos -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
  [ -n "${HOST}" ] && break
  sleep 10
done
URL="http://${HOST}"
echo "URL pública: ${URL}"
echo "APP_URL=${URL}" >> "${GITHUB_ENV:-/dev/null}"

OK=0
for i in $(seq 1 40); do
  if curl -sf -m 10 "${URL}/actuator/health" | grep -q '"status":"UP"'; then OK=1; break; fi
  sleep 15
done
echo "SMOKE_OK=${OK}" >> "${GITHUB_ENV:-/dev/null}"
test "${OK}" = "1"

echo "Generando tráfico de prueba (listado, creación y consultas a un pago inexistente)"
for i in $(seq 1 30); do
  curl -s -m 10 -o /dev/null "${URL}/api/pagos"
  curl -s -m 10 -o /dev/null -X POST "${URL}/api/pagos" -H 'Content-Type: application/json' \
    -d "{\"nombre\":\"pago-${i}\",\"orden\":\"ORD-${i}\",\"monto\":1000,\"estado\":\"PENDIENTE\"}"
  curl -s -m 10 -o /dev/null "${URL}/api/pagos/999999"
done
curl -sf -m 10 "${URL}/api/pagos" | head -c 300; echo
