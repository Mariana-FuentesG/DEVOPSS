#!/usr/bin/env bash
# Pruebas de aceptación de caja negra (EFT - IE13).
# Se ejecutan contra la imagen ya construida, corriendo como contenedor, ANTES de cualquier
# despliegue a producción. Validan el comportamiento esperado por el negocio sobre la API real.
# Uso: scripts/pruebas-aceptacion.sh [host:puerto]   (por defecto localhost:8080)
set -uo pipefail

BASE="http://${1:-localhost:8080}"
FALLAS=0
TOTAL=0
pasa()  { TOTAL=$((TOTAL + 1)); echo "  [OK]    $1"; }
falla() { TOTAL=$((TOTAL + 1)); FALLAS=$((FALLAS + 1)); echo "  [FALLA] $1"; }
codigo() { curl -s -m 10 -o /tmp/resp.json -w '%{http_code}' "$@"; }

echo "Esperando que la API responda en ${BASE} ..."
for i in $(seq 1 40); do
  curl -sf -m 5 "${BASE}/actuator/health" | grep -q '"status":"UP"' && break
  sleep 3
done

echo "== Escenario 1: el servicio está disponible"
[ "$(codigo "${BASE}/actuator/health")" = "200" ] && grep -q '"UP"' /tmp/resp.json \
  && pasa "GET /actuator/health responde 200 con estado UP" || falla "El servicio no está UP"

echo "== Escenario 2: registrar un pago"
C=$(codigo -X POST "${BASE}/api/pagos" -H 'Content-Type: application/json' \
  -d '{"nombre":"Entrada concierto","orden":"ORD-ACEP-1","monto":45990,"estado":"PENDIENTE"}')
ID=$(python3 -c "import json;print(json.load(open('/tmp/resp.json')).get('id',''))" 2>/dev/null || echo "")
[ "$C" = "201" ] && [ -n "$ID" ] && pasa "POST /api/pagos crea el pago (201, id=${ID})" || falla "No se pudo crear el pago (HTTP $C)"

echo "== Escenario 3: consultar el pago registrado"
C=$(codigo "${BASE}/api/pagos/${ID}")
[ "$C" = "200" ] && grep -q 'ORD-ACEP-1' /tmp/resp.json && pasa "GET /api/pagos/${ID} devuelve el pago creado" || falla "No se encontró el pago creado (HTTP $C)"

echo "== Escenario 4: el pago aparece en el listado"
C=$(codigo "${BASE}/api/pagos")
[ "$C" = "200" ] && grep -q 'ORD-ACEP-1' /tmp/resp.json && pasa "GET /api/pagos incluye el pago" || falla "El listado no incluye el pago (HTTP $C)"

echo "== Escenario 5: confirmar el pago (actualizar estado)"
C=$(codigo -X PUT "${BASE}/api/pagos/${ID}" -H 'Content-Type: application/json' \
  -d '{"nombre":"Entrada concierto","orden":"ORD-ACEP-1","monto":45990,"estado":"PAGADO"}')
[ "$C" = "200" ] && grep -q 'PAGADO' /tmp/resp.json && pasa "PUT /api/pagos/${ID} actualiza el estado a PAGADO" || falla "No se pudo actualizar el pago (HTTP $C)"

echo "== Escenario 6: rechazar datos inválidos"
C=$(codigo -X POST "${BASE}/api/pagos" -H 'Content-Type: application/json' -d '{"monto":100}')
[ "$C" = "400" ] && pasa "POST con datos incompletos es rechazado (400)" || falla "Datos inválidos no fueron rechazados (HTTP $C)"

echo "== Escenario 7: pago inexistente"
C=$(codigo "${BASE}/api/pagos/999999")
[ "$C" = "404" ] && pasa "GET de un pago inexistente responde 404" || falla "Pago inexistente no responde 404 (HTTP $C)"

echo "== Escenario 8: eliminar el pago"
C=$(codigo -X DELETE "${BASE}/api/pagos/${ID}")
C2=$(codigo "${BASE}/api/pagos/${ID}")
[ "$C" = "204" ] && [ "$C2" = "404" ] && pasa "DELETE elimina el pago (204) y ya no existe (404)" || falla "No se eliminó correctamente (HTTP $C / $C2)"

echo
echo "Resultado: $((TOTAL - FALLAS))/${TOTAL} escenarios aprobados"
{
  echo "### Pruebas de aceptación: $((TOTAL - FALLAS))/${TOTAL} escenarios aprobados"
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
[ "${FALLAS}" -eq 0 ] || { echo "PRUEBAS DE ACEPTACIÓN FALLIDAS: no se habilita el despliegue a producción."; exit 1; }
echo "PRUEBAS DE ACEPTACIÓN APROBADAS: se habilita el despliegue a producción."
