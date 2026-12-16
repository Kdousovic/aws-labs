# Supprime l'application (et son load balancer), le repository ECR, l'éventuelle instance Docker
# et le cluster.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

nom="lab-$PRENOM-docker"

echo
echo "Suppression DÉFINITIVE : Deployment et Service taskboard, repository $REPO, cluster $CLUSTER (pile $STACK), ressources Pod Identity, instance et rôle $nom s'ils existent."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

# D'abord le Service : c'est Kubernetes qui supprime le load balancer
if [ "$CLUSTER_ETAT" = ACTIVE ]; then
  aws eks update-kubeconfig --name "$CLUSTER" >/dev/null
  kubectl delete -f taskboard.yaml --ignore-not-found
  bash demo-pod-identity.sh nettoyer
fi

if aws ecr describe-repositories --repository-names "$REPO" >/dev/null 2>&1; then
  aws ecr delete-repository --repository-name "$REPO" --force >/dev/null
fi

INSTANCE=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=$nom" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].InstanceId" --output text | tr -d '\r')
if [ -n "$INSTANCE" ]; then
  aws ec2 terminate-instances --instance-ids $INSTANCE >/dev/null
  aws ec2 wait instance-terminated --instance-ids $INSTANCE
fi
if aws iam get-instance-profile --instance-profile-name "$nom" >/dev/null 2>&1; then
  aws iam remove-role-from-instance-profile --instance-profile-name "$nom" --role-name "$nom" 2>/dev/null || true
  aws iam delete-instance-profile --instance-profile-name "$nom"
fi
if aws iam get-role --role-name "$nom" >/dev/null 2>&1; then
  for p in AmazonSSMManagedInstanceCore AmazonEC2ContainerRegistryPowerUser; do
    aws iam detach-role-policy --role-name "$nom" --policy-arn "arn:aws:iam::aws:policy/$p" 2>/dev/null || true
  done
  aws iam delete-role --role-name "$nom"
fi
# Le cluster en dernier : environ 15 minutes
if aws cloudformation describe-stacks --stack-name "$STACK" >/dev/null 2>&1; then
  aws cloudformation delete-stack --stack-name "$STACK"
  echo "Suppression du cluster en cours (environ 15 min)..."
  aws cloudformation wait stack-delete-complete --stack-name "$STACK"
fi
echo "Terminé."
