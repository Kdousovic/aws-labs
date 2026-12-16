# Un pod lit un bucket S3 avec Pod Identity, sans aucune clé.
# Le cluster lab-$PRENOM doit exister (après source ../env.sh).
#   bash demo-pod-identity.sh            créer et tester
#   bash demo-pod-identity.sh nettoyer
set -euo pipefail
cd "$(dirname "$0")"

CLUSTER="lab-$PRENOM"
NOM="lab-$PRENOM-demo-s3"
SEAU="lab-$PRENOM-demo-$ACCOUNT"

aws eks update-kubeconfig --name "$CLUSTER" >/dev/null

association() {
  aws eks list-pod-identity-associations --cluster-name "$CLUSTER" --namespace default \
    --service-account demo-s3 --query "associations[0].associationId" --output text | tr -d '\r'
}

if [ "${1:-}" = nettoyer ]; then
  kubectl delete pod demo-s3 --ignore-not-found
  kubectl delete serviceaccount demo-s3 --ignore-not-found
  ID=$(association)
  [ "$ID" = None ] || aws eks delete-pod-identity-association --cluster-name "$CLUSTER" --association-id "$ID" >/dev/null
  aws iam delete-role-policy --role-name "$NOM" --policy-name lire-seau 2>/dev/null || true
  aws iam delete-role --role-name "$NOM" 2>/dev/null || true
  aws s3 rb "s3://$SEAU" --force 2>/dev/null || true
  echo "Ressources Pod Identity supprimées."
  exit 0
fi

echo "== 1. Un bucket et un fichier"
aws s3api head-bucket --bucket "$SEAU" >/dev/null 2>&1 || aws s3 mb "s3://$SEAU"
echo "Bonjour depuis S3, lu sans clé." | aws s3 cp - "s3://$SEAU/message.txt"

echo "== 2. Un rôle pour le principal pods.eks.amazonaws.com"
aws iam get-role --role-name "$NOM" >/dev/null 2>&1 ||
  aws iam create-role --role-name "$NOM" --assume-role-policy-document \
    '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"pods.eks.amazonaws.com"},"Action":["sts:AssumeRole","sts:TagSession"]}]}' >/dev/null
aws iam put-role-policy --role-name "$NOM" --policy-name lire-seau --policy-document \
  "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::$SEAU/*\"}]}"

echo "== 3. Un service account, associé au rôle"
kubectl get serviceaccount demo-s3 >/dev/null 2>&1 || kubectl create serviceaccount demo-s3
if [ "$(association)" = None ]; then
  sleep 10   # propagation IAM
  aws eks create-pod-identity-association --cluster-name "$CLUSTER" --namespace default \
    --service-account demo-s3 --role-arn "arn:aws:iam::$ACCOUNT:role/$NOM" >/dev/null
  sleep 10   # l'association doit être connue avant la création du pod
fi

echo "== 4. Un pod lit le fichier"
kubectl delete pod demo-s3 --ignore-not-found
kubectl run demo-s3 --image=public.ecr.aws/aws-cli/aws-cli:latest --restart=Never \
  --overrides='{"spec":{"serviceAccountName":"demo-s3"}}' -- s3 cp "s3://$SEAU/message.txt" -
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/demo-s3 --timeout=120s
kubectl logs demo-s3

echo "== Ce que EKS a injecté dans le pod (aucune clé)"
kubectl get pod demo-s3 -o yaml | grep -A1 "name: AWS_CONTAINER"
