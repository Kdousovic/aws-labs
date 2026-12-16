# Amène le lab 9 à la fin des étapes : cluster, image v1 dans ECR et application déployée. Relançable.
# Docker doit fonctionner, sauf si v1 est déjà poussée.
# Lancer avec : bash rattrapage.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

if ! aws cloudformation describe-stacks --stack-name "$STACK" >/dev/null 2>&1; then
  aws cloudformation create-stack --stack-name "$STACK" --template-body file://eks-cluster.yaml \
    --capabilities CAPABILITY_NAMED_IAM --parameters "${PARAMS[@]}" >/dev/null
fi
echo "Attente du cluster (jusqu'à 20 min)..."
aws cloudformation wait stack-create-complete --stack-name "$STACK"

aws ecr describe-repositories --repository-names "$REPO" >/dev/null 2>&1 ||
  aws ecr create-repository --repository-name "$REPO" --image-scanning-configuration scanOnPush=true >/dev/null

if ! aws ecr describe-images --repository-name "$REPO" --image-ids imageTag=v1 >/dev/null 2>&1; then
  aws ecr get-login-password | docker login --username AWS --password-stdin "$REGISTRE"
  docker build --platform linux/amd64 --provenance=false -t "$IMAGE" .
  docker push "$IMAGE"
fi

aws eks update-kubeconfig --name "$CLUSTER"
envsubst '$IMAGE $MON_IP' < taskboard.yaml | kubectl apply -f -
kubectl rollout status deployment/taskboard --timeout=180s
echo "Prêt. Reprenez à l'étape 7."
