#!/usr/bin/env bash
# Checks a cluster installed with ISSUER=selfsigned from the outside. CI runs it after install.sh.
set -euo pipefail

: "${DOMAIN:?Set DOMAIN}"
address=$(kubectl get service traefik -n kube-system -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fetch() { # host, path, further options of curl
  curl -sS --max-time 10 --cacert "$work/ca.crt" \
    --resolve "$1:443:$address" --resolve "$1:80:$address" "${@:3}" "https://$1$2"
}

check() { # description, command that has to succeed within 3 minutes
  for _ in {1..36}; do
    if "${@:2}" >"$work/out" 2>&1; then
      echo "✅ $1"
      return
    fi
    sleep 5
  done
  echo "❌ $1"
  cat "$work/out"
  exit 1
}

grafana() { # path below the proxy of a data source
  fetch "grafana.$DOMAIN" "/api/datasources/proxy/uid/$1" -f -u "admin:$password"
}

whoami_answers() { fetch "whoami.$DOMAIN" / -f | grep -q '^Hostname: whoami'; }
http_redirects() {
  curl -sS --max-time 10 -o /dev/null -w '%{http_code} %{redirect_url}' \
    --resolve "whoami.$DOMAIN:80:$address" "http://whoami.$DOMAIN/a" | tee /dev/stderr |
    grep -qx "301 https://whoami.$DOMAIN/a"
}
grafana_refuses() { [[ $(fetch "grafana.$DOMAIN" /api/org -o /dev/null -w '%{http_code}') == 401 ]]; }
metrics_collected() {
  grafana 'prometheus/api/v1/query?query=count(kube_pod_info%7Bnamespace=%22whoami%22%7D)' |
    jq -e '.data.result | length > 0'
}
targets_up() { grafana 'prometheus/api/v1/query?query=up==0' | tee /dev/stderr | jq -e '.data.result == []'; }
logs_collected() {
  grafana 'loki/loki/api/v1/query_range?query=%7Bnamespace=%22whoami%22,app=%22whoami%22%7D&since=1h' |
    jq -e '.data.result | length > 0'
}
volumes_bound() {
  kubectl get pvc -A -o json | tee /dev/stderr | jq -e '(.items | length > 0) and all(.items[]; .status.phase == "Bound")'
}
registry_refuses() { [[ $(fetch "registry.$DOMAIN" /v2/ -o /dev/null -w '%{http_code}') == 401 ]]; }
registry_accepts() { fetch "registry.$DOMAIN" /v2/ -f -u "$REGISTRY_USER"; }
registry_stores() {
  local location digest
  printf hello >"$work/blob"
  digest="sha256:$(sha256sum "$work/blob" | cut -d' ' -f1)"
  location=$(fetch "registry.$DOMAIN" /v2/test/blobs/uploads/ -f -u "$REGISTRY_USER" -X POST -D - -o /dev/null |
    tr -d '\r' | sed -n 's#^[Ll]ocation: \(https://[^/]*\)\?##p')
  fetch "registry.$DOMAIN" "$location&digest=$digest" -f -u "$REGISTRY_USER" \
    -X PUT -H 'Content-Type: application/octet-stream' --data-binary "@$work/blob" &&
    [[ $(fetch "registry.$DOMAIN" "/v2/test/blobs/$digest" -f -u "$REGISTRY_USER") == hello ]]
}

kubectl get secret home-ca -n cert-manager -o jsonpath='{.data.ca\.crt}' | base64 -d >"$work/ca.crt"
password=$(kubectl get secret grafana-admin -n observability -o jsonpath='{.data.password}' | base64 -d)

check "the application answers over HTTPS, with a valid certificate" whoami_answers
check "HTTP is redirected to HTTPS" http_redirects
check "Grafana asks for a password" grafana_refuses
check "Prometheus has the metrics of the application" metrics_collected
check "Prometheus reaches every target" targets_up
check "Loki has the logs of the application" logs_collected

if [[ -n ${REGISTRY_USER:-} ]]; then # name:password
  check "the registry asks for a password" registry_refuses
  check "the registry accepts the user" registry_accepts
  check "the registry stores and returns data" registry_stores
fi

check "every volume is bound" volumes_bound
