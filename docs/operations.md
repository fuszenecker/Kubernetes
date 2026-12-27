# 🔧 Operations

- [Upgrade](#upgrade)
- [Backup](#backup)
- [Storage](#storage)
- [Trusting the local authority](#trusting-the-local-authority)
- [Dynamic DNS](#dynamic-dns)
- [Troubleshooting](#troubleshooting)
- [Useful commands](#useful-commands)
- [Uninstall](#uninstall)

## Upgrade

```sh
git pull
./install-k3s.sh                      # if the version of K3s changed
DOMAIN=example.com EMAIL=you@example.com ./install.sh
```

For K3s, raise `K3S_VERSION` in [`install-k3s.sh`](../install-k3s.sh) one minor version at a time (1.37 → 1.38).
Read the release notes of the charts before a major version.

## Backup

Stop K3s, so that the files are consistent, and save its folder: the state of the cluster, the keys of the secrets,
and every `local-path` volume are in it.

```sh
sudo systemctl stop k3s
sudo tar -czf "k3s-$(date +%F).tar.gz" -C / var/lib/rancher/k3s/server var/lib/rancher/k3s/storage etc/rancher
sudo systemctl start k3s
```

The archive contains every secret: store it encrypted. The running containers are not stopped with K3s; if an
application writes a lot, scale it to 0 first.

## Storage

The default class, `local-path`, keeps a volume in a folder of the machine where the pod first started. It is the
right choice for one machine. It does not enforce the size of the volumes.

| You need | Use |
| --- | --- |
| One machine | `local-path` (nothing to do) |
| Files of a NAS | [csi-driver-nfs](https://github.com/kubernetes-csi/csi-driver-nfs) |
| Volumes replicated between 3 or more machines | [Longhorn](https://longhorn.io/docs/) |

## Trusting the local authority

With `ISSUER=selfsigned` the certificates are signed by an authority inside your cluster. Browsers accept them if
they trust it:

```sh
kubectl get secret home-ca -n cert-manager -o jsonpath='{.data.ca\.crt}' | base64 -d > home-ca.crt
sudo cp home-ca.crt /usr/local/share/ca-certificates/ && sudo update-ca-certificates
```

Firefox and phones have their own list, import the file there.

## Dynamic DNS

If your provider gives an update address (ClouDNS, DuckDNS and others do), a timer can call it every 15 minutes:

```sh
sudo install -m 600 /dev/stdin /etc/dyndns.env <<'EOF'
URL4=https://...
URL6=https://...
EOF
sudo cp host/dyndns.* /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now dyndns.timer
sudo systemctl start dyndns.service && systemctl status dyndns.service
```

The addresses are secrets: anyone who knows them can redirect your name. If you have only IPv4, delete the line of
`URL6` from the service.

## Troubleshooting

Go from the outside to the inside:

```sh
kubectl get gateways,httproutes -A            # PROGRAMMED has to be True
kubectl get certificates,challenges -A        # READY has to be True
kubectl get pods -A                           # Running, or Completed
kubectl get events -A --sort-by=.lastTimestamp | tail -20
kubectl logs -n kube-system deployment/traefik --tail=50
```

| Symptom | Usual reason |
| --- | --- |
| The certificate is not ready, there is a `challenge` | The name does not resolve to this machine, or port 80 is closed: `kubectl describe challenge -A` |
| `TRAEFIK DEFAULT CERT` in the browser | The certificate is not ready yet, or the `hostname` of the Gateway is different |
| 404 page not found | The `hostnames` of the `HTTPRoute` do not match, or its `parentRefs` is wrong |
| A pod is `Pending` | Not enough memory, or no volume: `kubectl describe pod` tells which |
| A pod is `CrashLoopBackOff` | `kubectl logs --previous` shows why the last one stopped |

## Useful commands

```sh
kubectl get pods -A -o wide --watch
kubectl top pods -A --sort-by=memory
kubectl logs -f -n myapp deployment/myapp
kubectl exec -it -n myapp deployment/myapp -- sh
kubectl debug -it -n myapp pod/POD --image=busybox --target=CONTAINER   # the image has no shell
kubectl port-forward -n observability service/prometheus-prometheus 9090
kubectl run -it --rm shell --image=busybox --restart=Never -- sh
kubectl rollout restart -n myapp deployment/myapp
kubectl rollout undo -n myapp deployment/myapp
kubectl completion bash | sudo tee /etc/bash_completion.d/kubectl > /dev/null

helm list -A
helm get values loki -n observability
```

[kubectl quick reference](https://kubernetes.io/docs/reference/kubectl/quick-reference/) ·
[Artifact Hub](https://artifacthub.io/)

## Uninstall

This deletes the cluster with every volume:

```sh
/usr/local/bin/k3s-uninstall.sh
```
