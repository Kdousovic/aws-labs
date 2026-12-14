# Termine l'instance du lab 4 et supprime son rôle. Le VPC reste.
# Lancer avec : bash supprimer.sh   (après source ../env.sh)
set -euo pipefail
cd "$(dirname "$0")"
source ids.sh

nom="lab-$PRENOM-ssm"

echo
echo "Suppression DÉFINITIVE : instance $INSTANCE (lab-$PRENOM-taskboard) et rôle $nom."
read -r -p "Tapez oui pour continuer : " reponse
[ "$reponse" = oui ] || { echo "Annulé."; exit 1; }

if [ "$INSTANCE" != None ]; then
  aws ec2 terminate-instances --instance-ids "$INSTANCE" >/dev/null
  aws ec2 wait instance-terminated --instance-ids "$INSTANCE"
fi

if aws iam get-instance-profile --instance-profile-name "$nom" >/dev/null 2>&1; then
  aws iam remove-role-from-instance-profile --instance-profile-name "$nom" --role-name "$nom" 2>/dev/null || true
  aws iam delete-instance-profile --instance-profile-name "$nom"
fi
if aws iam get-role --role-name "$nom" >/dev/null 2>&1; then
  aws iam detach-role-policy --role-name "$nom" \
    --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore 2>/dev/null || true
  aws iam delete-role --role-name "$nom"
fi
echo "Terminé. Le VPC est conservé."
