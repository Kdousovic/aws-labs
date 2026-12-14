# Crée le rôle de l'instance : lecture d'un seul secret + Session Manager. Relançable sans risque.
# Lancer avec : bash role.sh   (après source ../env.sh, secret créé)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

case "$SECRET_ARN" in
  arn:*) ;;
  *) echo "Secret introuvable : créez-le d'abord." >&2; exit 1 ;;
esac

nom="lab-$PRENOM-secret"

aws iam get-role --role-name "$nom" >/dev/null 2>&1 ||
  aws iam create-role --role-name "$nom" --assume-role-policy-document file://trust.json \
    --tags "Key=Name,Value=$nom" >/dev/null

sed "s|__SECRET_ARN__|$SECRET_ARN|" policy.json > policy.tmp.json
aws iam put-role-policy --role-name "$nom" --policy-name lire-un-secret --policy-document file://policy.tmp.json
aws iam attach-role-policy --role-name "$nom" \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore

aws iam get-instance-profile --instance-profile-name "$nom" >/dev/null 2>&1 ||
  aws iam create-instance-profile --instance-profile-name "$nom" --tags "Key=Name,Value=$nom" >/dev/null

role=$(aws iam get-instance-profile --instance-profile-name "$nom" \
  --query "InstanceProfile.Roles[0].RoleName" --output text | tr -d '\r')
if [ "$role" != "$nom" ]; then
  aws iam add-role-to-instance-profile --instance-profile-name "$nom" --role-name "$nom"
  sleep 15  # propagation IAM
fi

echo "Rôle et instance profile prêts : $nom"
