# Crée le rôle et l'instance profile Session Manager. Relançable sans risque.
# Lancer avec : bash role.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"

nom="lab-$PRENOM-ssm"

aws iam get-role --role-name "$nom" >/dev/null 2>&1 ||
  aws iam create-role --role-name "$nom" --assume-role-policy-document file://trust.json \
    --tags "Key=Name,Value=$nom" >/dev/null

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
