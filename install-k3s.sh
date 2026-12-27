#!/usr/bin/env bash
# Installs K3s on this machine (Debian, Ubuntu, Raspberry Pi OS). It can be run again, e.g. to upgrade.
set -euo pipefail
cd "$(dirname "$0")"

K3S_VERSION=v1.37.4+k3s1

sudo install -D -m 600 host/k3s-config.yaml /etc/rancher/k3s/config.yaml
sudo install -D -m 600 host/traefik-config.yaml /var/lib/rancher/k3s/server/manifests/traefik-config.yaml

installer=$(mktemp)
trap 'rm -f "$installer"' EXIT
curl -fsSL https://get.k3s.io -o "$installer"
sudo env INSTALL_K3S_VERSION="$K3S_VERSION" sh "$installer"

config=$HOME/.kube/k3s.yaml
mkdir -p "$HOME/.kube"
sudo install -m 600 -o "$(id -u)" -g "$(id -g)" /etc/rancher/k3s/k3s.yaml "$config"

echo "K3s $K3S_VERSION is running. For kubectl and helm:"
echo "  export KUBECONFIG=$config"
