#!/usr/bin/env bash
# Installs or updates everything in the cluster that kubectl points to. It can be run again.
#
#   DOMAIN=example.com EMAIL=you@example.com ./install.sh     certificates of Let's Encrypt
#   DOMAIN=home.arpa ISSUER=selfsigned ./install.sh           certificates of a local authority
set -euo pipefail
cd "$(dirname "$0")"

ISSUER=${ISSUER:-letsencrypt}
: "${DOMAIN:?Set DOMAIN, e.g. DOMAIN=example.com}"
if [[ $ISSUER == letsencrypt ]]; then
  : "${EMAIL:?Set EMAIL for Let\'s Encrypt, or ISSUER=selfsigned}"
fi
export DOMAIN EMAIL=${EMAIL:-}

step() { printf '\n\e[1;32m== %s\e[0m\n' "$*"; }

# Only these two variables are replaced
# shellcheck disable=SC2016
apply() { envsubst '$DOMAIN $EMAIL' <"$1" | kubectl apply -f -; }

chart() { # name, namespace
  helm dependency update "charts/$1" >/dev/null
  helm upgrade --install "$1" "charts/$1/charts/$1"-*.tgz --values "charts/$1/values.yaml" \
    --namespace "$2" --create-namespace --wait --timeout 15m
}

retry() {
  for _ in {1..60}; do
    if "$@"; then return; fi
    sleep 5
  done
  echo "Gave up: $*" >&2
  return 1
}

step "Waiting for the Gateway API of Traefik"
retry kubectl get crd gateways.gateway.networking.k8s.io httproutes.gateway.networking.k8s.io
kubectl wait --for=condition=Established --timeout=2m crd/gateways.gateway.networking.k8s.io

step "Certificates"
chart cert-manager cert-manager
retry apply "platform/issuer-$ISSUER.yaml" # the webhook may need a few seconds
kubectl wait --for=condition=Ready --timeout=3m clusterissuer/default

step "Gateway"
apply platform/gateway.yaml

step "Observability"
kubectl create namespace observability --dry-run=client -o yaml | kubectl apply -f -
if ! kubectl get secret grafana-admin -n observability >/dev/null 2>&1; then
  password=$(head -c 24 /dev/urandom | base64 | tr -d '/+=')
  kubectl create secret generic grafana-admin -n observability \
    --from-literal=username=admin --from-literal=password="$password"
fi
chart kube-prometheus-stack observability
chart loki observability
chart alloy observability
apply platform/grafana.yaml

step "Example application"
apply apps/whoami.yaml
kubectl rollout status deployment/whoami -n whoami --timeout=3m

step "Ready"
echo "  https://whoami.$DOMAIN"
echo "  https://grafana.$DOMAIN   user: admin, password:"
echo "    kubectl get secret grafana-admin -n observability -o jsonpath='{.data.password}' | base64 -d; echo"
