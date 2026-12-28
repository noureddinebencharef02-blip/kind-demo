# kind demo: from zero to NodePort

You need Docker installed and running (Docker Desktop, or Docker on Linux / WSL2).
Run everything from this folder.

For a detailed explanation of every step, read the [PDF guide](kind-guide.pdf).

## Scene 1: create the cluster

```bash
bash setup-cluster.sh
```

## Scene 2: build the image

```bash
docker build -t nour-web:v1 .
```

## Scene 3: load the image into kind

The kind nodes cannot see the images on your computer until you load them.

```bash
kind load docker-image nour-web:v1 --name nour-cluster
```

## Scene 4: deploy the application

```bash
kubectl apply -f k8s/deployment.yaml
kubectl rollout status deployment/nour-web
kubectl get pods -o wide
```

## Scene 5: expose it with a NodePort Service

```bash
kubectl apply -f k8s/service.yaml
kubectl get service nour-web
```

Open http://localhost:30080

## Start again for another take

```bash
kind delete cluster --name nour-cluster
```
