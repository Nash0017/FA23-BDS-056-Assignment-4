#!/usr/bin/env bash
set -euo pipefail

cd /opt/assignment4/ops/jenkins
: "${IMAGE_REPOSITORY:?Set IMAGE_REPOSITORY to the repository Jenkins will push}"
install -d -o 1000 -g 1000 -m 0700 runtime runtime/ssh runtime/docker
test -s runtime/ssh/github-deploy
test -s runtime/ssh/known_hosts

for name in jenkins-admin webhook-secret; do
  if [ ! -s "runtime/$name" ]; then
    printf '%s' "$(openssl rand -hex 24)" > "runtime/$name"
    chown 1000:1000 "runtime/$name"
    chmod 0600 "runtime/$name"
  fi
done

kubectl apply -f kubernetes-access.yaml
for attempt in $(seq 1 15); do
  DEPLOY_TOKEN="$(kubectl -n tasktracker get secret jenkins-deployer-token -o jsonpath='{.data.token}' | base64 -d)"
  [ -z "$DEPLOY_TOKEN" ] || break
  sleep 1
done
test -n "$DEPLOY_TOKEN"
CA_DATA="$(kubectl -n tasktracker get secret jenkins-deployer-token -o jsonpath='{.data.ca\.crt}')"
test -n "$CA_DATA"

(umask 077; cat >runtime/kubeconfig <<EOF
apiVersion: v1
kind: Config
clusters:
  - name: k3s
    cluster:
      server: https://127.0.0.1:6443
      certificate-authority-data: $CA_DATA
contexts:
  - name: jenkins
    context:
      cluster: k3s
      namespace: tasktracker
      user: jenkins-deployer
current-context: jenkins
users:
  - name: jenkins-deployer
    user:
      token: $DEPLOY_TOKEN
EOF
)
chown 1000:1000 runtime/kubeconfig
chmod 0600 runtime/kubeconfig
printf 'DOCKER_GID=%s\nIMAGE_REPOSITORY=%s\nKUBECTL_VERSION=%s\n' \
  "$(stat -c '%g' /var/run/docker.sock)" "$IMAGE_REPOSITORY" \
  "$(kubectl version --output=json | python3 -c 'import json,sys; print(json.load(sys.stdin)["serverVersion"]["gitVersion"].split("+")[0])')" >.env

docker compose up -d --build
install -m 0644 assignment4-webhook.service /etc/systemd/system/assignment4-webhook.service
systemctl daemon-reload
systemctl enable --now assignment4-webhook
