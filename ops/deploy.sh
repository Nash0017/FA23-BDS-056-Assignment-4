#!/usr/bin/env bash
set -euo pipefail

cd /opt/assignment4
: "${WEB_IMAGE:?Set WEB_IMAGE to the built image and immutable tag}"

kubectl apply -f k8s/namespace.yaml
if ! kubectl -n tasktracker get secret mysql-auth >/dev/null 2>&1; then
  kubectl -n tasktracker create secret generic mysql-auth \
    --from-literal=MYSQL_DATABASE=tasktracker \
    --from-literal=MYSQL_USER=tasktracker \
    --from-literal=MYSQL_PASSWORD="$(openssl rand -hex 24)" \
    --from-literal=MYSQL_ROOT_PASSWORD="$(openssl rand -hex 24)"
fi

kubectl apply -f k8s/database-pvc.yaml -f k8s/database-deployment.yaml -f k8s/database-service.yaml
kubectl -n tasktracker rollout status deployment/mysql --timeout=240s
export WEB_IMAGE
envsubst '${WEB_IMAGE}' < k8s/web-deployment.yaml | kubectl apply -f -
kubectl apply -f k8s/web-service.yaml -f k8s/web-hpa.yaml
kubectl -n tasktracker rollout status deployment/tasktracker --timeout=240s
