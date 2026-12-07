#!/usr/bin/env bash
# Auditoría de cumplimiento del repositorio (EP3 - IE5).
# Reglas basadas en OWASP Top 10 (A02/A05), CIS Docker Benchmark y buenas prácticas de Kubernetes.
# Termina con código 1 si alguna regla crítica falla: el pipeline se detiene.
set -uo pipefail

FALLAS=0
ok()    { echo "  [OK]    $1"; }
falla() { echo "  [FALLA] $1"; FALLAS=$((FALLAS + 1)); }

echo "== 1. Secretos expuestos en el código (OWASP A02 / ISO 27001 A.8.12)"
PATRONES='(AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|ghp_[0-9A-Za-z]{36}|-----BEGIN (RSA|EC|OPENSSH) PRIVATE KEY-----|(password|passwd|secret|token|api[_-]?key)[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"'$]{8,}["'"'"'])'
HALLAZGOS=$(grep -RInE "${PATRONES}" --exclude-dir=.git --exclude-dir=target --exclude-dir=audit --exclude='*.md' . || true)
if [ -n "${HALLAZGOS}" ]; then falla "Posibles secretos en el código:"; echo "${HALLAZGOS}" | sed 's/^/          /'; else ok "Sin secretos en texto plano"; fi
if git ls-files | grep -qE '(^|/)\.env($|\.)|\.pem$|\.key$'; then falla "Archivos de secretos versionados (.env, .pem, .key)"; else ok "Sin archivos de secretos versionados"; fi

echo "== 2. Imagen Docker (CIS Docker Benchmark 4.1 / 4.6)"
grep -qE '^USER[[:space:]]+[0-9]+' Dockerfile && ok "Usuario no root con UID numérico" || falla "El Dockerfile no define USER numérico no root"
grep -q '^HEALTHCHECK' Dockerfile && ok "HEALTHCHECK definido" || falla "Falta HEALTHCHECK en el Dockerfile"
# Las etapas internas del multi-stage (FROM deps AS test) no son imágenes externas
ETAPAS=$(grep -iE '^FROM .+ AS ' Dockerfile | awk '{print $NF}' | tr '\n' '|' | sed 's/|$//')
EXTERNAS=$(grep -E '^FROM' Dockerfile | awk '{print $2}' | grep -vxE "${ETAPAS:-__ninguna__}" || true)
if echo "${EXTERNAS}" | grep -qE ':latest$|^[^:]+$'; then falla "Imagen base sin versión fija (latest)"; else ok "Imágenes base con versión fija"; fi
grep -q '^\.env' .dockerignore && ok ".dockerignore excluye archivos de secretos" || falla ".dockerignore no excluye .env"

echo "== 3. Manifiestos de Kubernetes (seguridad y disponibilidad)"
for f in k8s/deployment.yaml; do
  grep -q 'runAsNonRoot: true' "$f" && ok "$f: runAsNonRoot" || falla "$f: falta runAsNonRoot"
  grep -q 'allowPrivilegeEscalation: false' "$f" && ok "$f: sin escalamiento de privilegios" || falla "$f: falta allowPrivilegeEscalation: false"
  grep -q 'limits:' "$f" && ok "$f: límites de recursos" || falla "$f: faltan resources.limits"
  grep -q 'readinessProbe:' "$f" && grep -q 'livenessProbe:' "$f" && ok "$f: probes de salud" || falla "$f: faltan probes"
  if grep -qE 'image:.*:latest' "$f"; then falla "$f: usa tag latest"; else ok "$f: imagen sin tag latest"; fi
done

echo "== 4. Pipeline (gobernanza)"
if grep -q 'continue-on-error: true' .github/workflows/*.yml; then falla "Hay compuertas con continue-on-error"; else ok "Ninguna compuerta ignora fallos"; fi
grep -q 'sonar.qualitygate.wait=true' .github/workflows/ci.yml && ok "Quality Gate bloqueante" || falla "SonarCloud no espera el Quality Gate"
grep -q 'severity-threshold=high' .github/workflows/ci.yml && ok "Snyk bloquea severidad alta" || falla "Snyk sin umbral de bloqueo"
grep -q -- '--exit-code 1' .github/workflows/ci.yml && ok "Trivy bloquea CVE críticas" || falla "Trivy no bloquea"
[ -f .github/dependabot.yml ] && ok "Dependabot configurado" || falla "Falta Dependabot"
grep -q 'gitleaks' .github/workflows/ci.yml && ok "Gitleaks busca secretos en el código" || falla "Falta escaneo de secretos (Gitleaks)"
grep -q 'target test' .github/workflows/ci.yml && ok "Pruebas ejecutadas dentro de un contenedor" || falla "Las pruebas no corren dentro de un contenedor"
grep -q 'pruebas-aceptacion.sh' .github/workflows/ci.yml && ok "Pruebas de aceptación antes de producción" || falla "Faltan pruebas de aceptación"
grep -q 'name: production' .github/workflows/ci.yml && ok "Producción protegida con aprobación (environment production)" || falla "Producción sin aprobación manual"

echo
if [ "${FALLAS}" -gt 0 ]; then
  echo "AUDITORÍA FALLIDA: ${FALLAS} regla(s) incumplida(s). El pipeline se detiene."
  exit 1
fi
echo "AUDITORÍA APROBADA: todas las reglas cumplen."
