# 📦 Private registry

Create the namespace and the first user. `htpasswd` is in the package `apache2-utils`; it asks for the password:

```sh
kubectl create namespace registry
htpasswd -Bc users robert
kubectl create secret generic registry-users -n registry --from-file=htpasswd=users
rm users
```

Install the registry:

```sh
DOMAIN=example.com envsubst '$DOMAIN' < optional/registry.yaml | kubectl apply -f -
```

Push an image:

```sh
docker login registry.example.com
docker tag myapp registry.example.com/myapp:1.0.0
docker push registry.example.com/myapp:1.0.0
```

The cluster has to log in, too. In the namespace of the application:

```sh
kubectl create secret docker-registry registry -n myapp \
  --docker-server=registry.example.com --docker-username=robert --docker-password="$PASSWORD"
```

and in the pod specification:

```yaml
imagePullSecrets:
  - name: registry
```

With a [local authority](operations.md#trusting-the-local-authority) the machine has to trust it, and K3s has to be
restarted after that.

## Free the space of deleted images

```sh
kubectl exec -n registry deployment/registry -- \
  registry garbage-collect --delete-untagged /etc/distribution/config.yml
```

Do not push while it runs.
