#!/usr/bin/env bash
# Despliegue del microservicio Pagos en Amazon EKS con Istio, Prometheus, Kiali y Grafana (EP3).
# Uso: IMAGE=<uri-imagen> CLUSTER=pagos-eks AWS_REGION=us-east-1 scripts/deploy-eks.sh
set -euo pipefail

CLUSTER="${CLUSTER:-pagos-eks}"
AWS_REGION="${AWS_REGION:-us-east-1}"
NAMESPACE="pagos"
ISTIO_VERSION="${ISTIO_VERSION:-1.26.2}"
ISTIO_ADDONS="https://raw.githubusercontent.com/istio/istio/release-${ISTIO_VERSION%.*}/samples/addons"
: "${IMAGE:?Falta la variable IMAGE}"

echo "==> kubeconfig del clúster ${CLUSTER}"
aws eks update-kubeconfig --name "${CLUSTER}" --region "${AWS_REGION}"
kubectl get nodes -o wide

echo "==> metrics-server (requerido por el HPA)"
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

echo "==> Istio ${ISTIO_VERSION} (perfil demo con recursos mínimos)"
if ! kubectl get deploy istiod -n istio-system >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSfL \
    "https://github.com/istio/istio/releases/download/${ISTIO_VERSION}/istio-${ISTIO_VERSION}-linux-amd64.tar.gz" \
    | tar -xz -C /tmp
  "/tmp/istio-${ISTIO_VERSION}/bin/istioctl" install \
    --set profile=demo \
    --set values.pilot.resources.requests.memory=256Mi \
    --set values.pilot.resources.requests.cpu=100m \
    --set values.global.proxy.resources.requests.cpu=50m \
    --set values.global.proxy.resources.requests.memory=128Mi \
    -y
else
  echo "Istio ya instalado"
fi

echo "==> Addons de observabilidad: Prometheus, Kiali y Grafana"
kubectl apply -f "${ISTIO_ADDONS}/prometheus.yaml"
kubectl apply -f "${ISTIO_ADDONS}/kiali.yaml"
kubectl apply -f "${ISTIO_ADDONS}/grafana.yaml"
kubectl apply -f k8s/eks/kiali-lb.yaml -f k8s/eks/grafana-lb.yaml

echo "==> Microservicio pagos-svc (${IMAGE})"
kubectl apply -f k8s/eks/namespace.yaml
sed "s|image: pagos-svc:local|image: ${IMAGE}|" k8s/deployment.yaml | kubectl apply -n "${NAMESPACE}" -f -
kubectl apply -n "${NAMESPACE}" -f k8s/service.yaml -f k8s/hpa.yaml -f k8s/eks/service-lb.yaml
kubectl annotate deployment/pagos-svc -n "${NAMESPACE}" --overwrite \
  kubernetes.io/change-cause="commit ${GITHUB_SHA:-local} - imagen ${IMAGE}"
kubectl rollout status deployment/pagos-svc -n "${NAMESPACE}" --timeout=600s
kubectl get deploy,pods,svc,hpa -n "${NAMESPACE}" -o wide
