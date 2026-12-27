# ☸️ Kubernetes at home

[![CI](https://github.com/fuszenecker/Kubernetes/actions/workflows/ci.yml/badge.svg)](https://github.com/fuszenecker/Kubernetes/actions/workflows/ci.yml)

**From a bare Linux box to a working cluster with two scripts:** automatic HTTPS, metrics, logs, dashboards,
and an example application to copy. Made for one small machine with [K3s](https://k3s.io).

Everything here is tested: CI installs a real K3s on an empty machine with these same scripts, opens the
applications over HTTPS, and looks for their metrics and logs, at every change and once a month.

```mermaid
flowchart LR
    I((Internet)) -->|80, 443| T[Traefik<br/>Gateway API]
    T --> A[Your applications]
    T --> G[Grafana]
    C[cert-manager<br/>Let's Encrypt] -.->|certificates| T
    A -.->|metrics| P[Prometheus] --> G
    A -.->|logs| L[Alloy → Loki] --> G
```

## Quick start

You need a Debian-like Linux with 8 GB of memory (a fresh installation uses about 3.5 GB, the system
included), [Helm](https://helm.sh/docs/intro/install/), and `envsubst`
(package `gettext-base`).

```sh
git clone https://github.com/fuszenecker/Kubernetes.git && cd Kubernetes

./install-k3s.sh
export KUBECONFIG=~/.kube/k3s.yaml

DOMAIN=example.com EMAIL=you@example.com ./install.sh
```

Then open `https://whoami.example.com` and `https://grafana.example.com`. The last lines of the script tell how
to get the password of Grafana.

| Your situation | What to do |
| --- | --- |
| Public name, ports 80 and 443 are open | As above: the certificates come from Let's Encrypt |
| Home network only | `DOMAIN=home.arpa ISSUER=selfsigned ./install.sh`, and [trust the authority](docs/operations.md#trusting-the-local-authority) |
| Changing IP address | [Dynamic DNS](docs/operations.md#dynamic-dns) |
| The cluster exists already | Skip `install-k3s.sh`; Traefik needs the settings of [`host/traefik-config.yaml`](host/traefik-config.yaml) |

`whoami` and `grafana` have to resolve to your machine; a wildcard record (`*.example.com`) covers every
application. The scripts can be run again at any time: that is how you upgrade, too.

## What is installed

| Component | Task | Version is in |
| --- | --- | --- |
| K3s | Kubernetes, with Traefik, storage (`local-path`) and network policies | [`install-k3s.sh`](install-k3s.sh) |
| cert-manager | Gets and renews the certificates | [`charts/cert-manager`](charts/cert-manager) |
| Prometheus, Grafana | Metrics, kept for 15 days, and dashboards | [`charts/kube-prometheus-stack`](charts/kube-prometheus-stack) |
| Loki | Logs, kept for 14 days | [`charts/loki`](charts/loki) |
| Alloy | Collects the logs of every pod | [`charts/alloy`](charts/alloy) |
| Registry (optional) | Your own container images | [`optional/registry.yaml`](optional/registry.yaml) |

The versions are pinned. Dependabot proposes the new ones of the charts and of the images, and CI tries them; the
version of K3s is raised by hand.

## Your own application

Copy [`apps/whoami.yaml`](apps/whoami.yaml), and replace the name, the image and the port. It has everything a
small service needs: a namespace that allows only restricted pods, a deployment that does not run as root, a
service, and a `Gateway` with its own name and certificate.

```sh
DOMAIN=example.com envsubst '$DOMAIN' < apps/myapp.yaml | kubectl apply -f -
```

The logs are collected without any setting. For metrics see [docs/observability.md](docs/observability.md#metrics).

## Guides

| Guide | Contents |
| --- | --- |
| [Observability](docs/observability.md) | Logs and metrics of a .NET application, LogQL and PromQL examples |
| [Registry](docs/registry.md) | A private container registry with users |
| [Operations](docs/operations.md) | Upgrade, backup, storage, dynamic DNS, troubleshooting, useful commands |

> Looking for the older notes (RKE2, NGINX Ingress, OpenSearch, Kibana, Rancher)? They are in the
> [history](https://github.com/fuszenecker/Kubernetes/tree/8e09833de61253de167159bd8d09560b1f8b9561).
